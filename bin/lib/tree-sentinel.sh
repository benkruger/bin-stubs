#!/usr/bin/env bash

GATE_LIB="${BASH_SOURCE[0]%/*}"
GATE_FROM="${GATE_FROM:-${BASH_SOURCE[1]}}"
GATE_DRIVER="${GATE_FROM%/*}"
[ "$GATE_DRIVER" != "$GATE_FROM" ] || GATE_DRIVER=.
# shellcheck source=apps.sh
. "${GATE_LIB:-/}/apps.sh"
# shellcheck source=tmp.sh
. "${GATE_LIB:-/}/tmp.sh"
# shellcheck source=workspace.sh
. "${GATE_LIB:-/}/workspace.sh"
GATE_LIB="$(cd "${GATE_LIB:-/}" && pwd)"
GATE_DRIVER="$(cd "${GATE_DRIVER:-/}" && pwd)"

ancestor_names() { echo .shellcheckrc shellcheckrc; }
input_tools() { return 0; }
config_chains() { return 0; }
outside_seeds() { return 0; }
outside_reads() {
  [ ! -f "$GATE_DRIVER/lib/inputs.pl" ] || printf '%s\n' "$GATE_DRIVER/lib/inputs.pl"
}
if [ "${GATE_DRIVER##*/}" = bin ]; then
  input_tools() { echo shellcheck shfmt markdownlint-cli2; }
else
  # shellcheck source=/dev/null
  . "$GATE_DRIVER/lib/inputs.sh"
fi
read -r -a ANCESTOR_NAMES < <(ancestor_names)

gate_fingerprint() {
  local f base="${GATE_LIB%/*}" driver files=()
  driver="${GATE_DRIVER#"$base"}"
  driver="${driver#/}"
  while IFS= read -r -d '' f; do
    [ -f "$base/$f" ] && files+=("$f")
  done < <(git -C "$base" ls-files -z --cached --others --exclude-standard -- "${GATE_LIB#"$base"/}" \
    "${driver:-.}" | LC_ALL=C sort -zu)
  paste -d ' ' <(printf '%s\n' "${files[@]}") <(cd "$base" && git hash-object -- "${files[@]}")
}

tool_inputs() {
  local tool path real package
  [ -z "${TOOLCHAIN_VERSION:-}" ] || printf 'toolchain %s\n' "$TOOLCHAIN_VERSION"
  for tool in $(input_tools); do
    path="$(command -v "$tool")" || continue
    real="$(perl -MCwd=abs_path -e 'print abs_path($ARGV[0]) // $ARGV[0]' "$path")"
    case "$real" in
      */markdownlint-cli2/*) package="${real%/markdownlint-cli2/*}/markdownlint-cli2/package.json" ;;
      *) package="" ;;
    esac
    if [ -n "$package" ]; then
      printf 'tool %s %s\n' "$tool" "$(git hash-object --no-filters -- "$package")"
    else
      printf 'tool %s %s\n' "$tool" "$("$path" --version 2>&1 | tr '\n' ' ')"
    fi
  done
}

other_checkouts() {
  local top path dir
  top="$(git rev-parse --show-toplevel)"
  while IFS= read -r path; do
    path="$(cd "$path" 2>/dev/null && pwd -P)" || continue
    [ "$path" = "$top" ] || printf '%s\n' "$path"
  done < <(git worktree list --porcelain 2>/dev/null |
    awk '/^worktree /{ path = substr($0, 10) } /^bare$/{ path = "" } /^$/{ if (path != "") print path; path = "" }')
  dir="${top%/*}"
  while [ -n "$dir" ] && [ "$dir" != "${HOME:-}" ]; do
    [ ! -e "$dir/.git" ] || printf '%s\n' "$dir"
    dir="${dir%/*}"
  done
}

nested_configs() {
  local top="$1" main="$2" dir="${1%/*}" name sum
  while :; do
    for name in "${ANCESTOR_NAMES[@]}"; do
      [ -f "$dir/$name" ] || continue
      [ ! -f "$top/$name" ] || continue
      sum="$(git hash-object --no-filters -- "$dir/$name")" || return 1
      printf '@%s/%s %s\n' "${dir#"$main"}" "$name" "$sum"
    done
    [ "$dir" != "$main" ] || return 0
    dir="${dir%/*}"
  done
}

ancestor_configs() {
  local dir top main up="" name sum
  dir="$(pwd -P)"
  top="$(git rev-parse --show-toplevel)"
  main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')" || main=""
  [ -z "$main" ] || main="$(cd "$main" 2>/dev/null && pwd -P)" || main=""
  case "$top" in
    "$main"/?*) ;;
    *) main="" ;;
  esac
  while [ -n "$dir" ]; do
    if [ -n "$main" ] && [ "$dir" = "$top" ]; then
      nested_configs "$top" "$main" || return 1
      dir="$main"
    fi
    dir="${dir%/*}"
    case "$dir/" in
      "${main:-$top}"/*) up="../$up" ;;
      *) up="above/" ;;
    esac
    for name in "${ANCESTOR_NAMES[@]}"; do
      [ -f "$dir/$name" ] || continue
      sum="$(git hash-object --no-filters -- "$dir/$name")" || return 1
      printf '%s%s %s\n' "$up" "$name" "$sum"
    done
  done
}

untracked_kept() {
  local path name skip
  while IFS= read -r -d '' path; do
    skip=0
    for name in "$@"; do
      case "$path" in
        "$name" | "$name"/*)
          skip=1
          break
          ;;
      esac
    done
    [ "$skip" -eq 1 ] || printf '%s\0' "$path"
  done
}

content_tree() {
  local dir real prefix tree rc=0
  dir="$(tmp_dir bin-lib-tree-sentinel)"
  real="$(git rev-parse --path-format=absolute --git-path index)" || rc=$?
  [ "$rc" -ne 0 ] || cp "$real" "$dir/index" || rc=$?
  prefix="$(git rev-parse --show-prefix)" || rc=$?
  if [ "$rc" -eq 0 ]; then
    GIT_INDEX_FILE="$dir/index" git add -u &&
      git ls-files -z --others --exclude-standard -- . | untracked_kept "$@" |
      GIT_INDEX_FILE="$dir/index" git update-index --add -z --stdin &&
      GIT_INDEX_FILE="$dir/index" git rm -r -q --cached --ignore-unmatch -- ':(glob)**/.ci-timeout' "$@" &&
      tree="$(GIT_INDEX_FILE="$dir/index" git write-tree ${prefix:+"--prefix=$prefix"})" || rc=$?
  fi
  [ "$rc" -eq 0 ] || return "$rc"
  printf '%s\n' "$tree"
}

LEFT_OUT=()
leave_out() {
  local d path
  LEFT_OUT=(CLAUDE.md README.md)
  for d in ./*/; do
    if is_app_dir "$d"; then
      d="${d%/}"
      LEFT_OUT+=("${d#./}")
    fi
  done
  while IFS= read -r -d '' path; do
    LEFT_OUT+=("$path")
  done < <(git ls-files -z --cached --others --exclude-standard -- ':(glob).claude/**/*.md' ':(glob)checks/**/*.md')
}

configs_above() {
  local dir top name
  dir="$(pwd -P)"
  top="$(git rev-parse --show-toplevel)"
  while [ "$dir" != "$top" ] && [ -n "$dir" ]; do
    dir="${dir%/*}"
    for name in "$@"; do
      [ ! -f "$dir/$name" ] || printf '%s\n' "$dir/$name"
    done
  done
}

outside_list() {
  outside_seeds | perl -MCwd=abs_path -MFile::Basename=dirname -MFile::Spec -e '
    use strict;
    use warnings;
    our ($lib, $app, $top, $packages, $unresolved, $loads_env);
    our (%scanned, %missing, @found, @own, @left_out, @env_lock);
    my ($reads, $above);
    ($reads, $lib, $above, $packages, @left_out) = @ARGV;
    require "$lib/path_label.pl";
    my %left_out = map { $_ => 1 } @left_out;
    $app = abs_path(".");
    $top = abs_path($above) // $app;
    my %seen;
    sub inside {
      my ($path) = @_;
      return $path eq $app || index($path, "$app/") == 0;
    }
    sub left_out {
      my ($path) = @_;
      while (length $path) {
        return 1 if $left_out{$path};
        $path =~ s{/?[^/]*\z}{};
      }
      return 0;
    }
    sub hashed_already {
      my ($path) = @_;
      return inside($path) && ($path eq $app || !left_out(substr $path, length "$app/"));
    }
    sub git_files {
      my ($dir) = @_;
      open my $saved, ">&", \*STDERR or die "stderr: $!\n";
      open STDERR, ">", "/dev/null" or die "stderr: $!\n";
      my @files;
      open my $git, "-|", "git", "-C", $dir, "ls-files", "-z", "--cached", "--others", "--exclude-standard" or die "git: $!\n";
      local $/ = "\0";
      while (my $file = <$git>) {
        chomp $file;
        push @files, "$dir/$file" unless $file =~ m{(?:\A|/)\.ci-timeout\z};
      }
      close $git or @files = ();
      open STDERR, ">&", $saved or die "stderr: $!\n";
      return map { !-e "$_/.git" ? $_ : foreign($_, $top) ? () : git_files(s{/\z}{}r) } @files;
    }
    sub note {
      my ($path) = @_;
      my $real = abs_path($path);
      return unless defined $real && -e $real;
      return if hashed_already($real) || foreign($real, $top) || $seen{$real}++;
      if (-d $real) {
        push @found, grep { -f $_ && !-l $_ } git_files($real);
      } elsif (-f $real && $real !~ m{/\.ci-timeout\z}) {
        push @found, $real;
      }
    }
    sub slurp {
      my ($path) = @_;
      open my $fh, "<", $path or return "";
      local $/;
      my $text = <$fh>;
      return $text // "";
    }
    sub resolve {
      my ($base, $path) = @_;
      return $path =~ m{\A/} ? $path : "$base/$path";
    }
    @own = grep { !left_out(substr $_, 2) } git_files(".");
    my %own = map { $app . substr($_, 1) => 1 } @own;
    sub named {
      my ($path) = @_;
      my $real = abs_path($path);
      if (!defined $real || !-f $real || foreign($real, $top)) {
        $missing{path_label($path, $app, $top)} = $path;
      } elsif (!$own{$real} && !$seen{$real}++) {
        push @found, $real;
      }
    }
    for my $file (@own) {
      note($file) if -l $file;
    }
    while (my $seed = <STDIN>) {
      chomp $seed;
      my ($kind, $path) = split /\t/, $seed, 2;
      next unless defined $path && length $path;
      if ($kind eq "unresolved") {
        $unresolved = $path;
      } elsif ($kind eq "missing") {
        $missing{path_label($path, $app, $top)} = $path;
      } elsif ($kind eq "input") {
        named($path) unless foreign($path, $top);
      } else {
        note($path);
      }
    }
    require $reads if length $reads;
    if (my ($lock, $loader) = @env_lock) {
      my $at = $app;
      $at = dirname($at) until -f "$at/$lock" || $at eq $top || $at eq "/";
      $loads_env = slurp("$at/$lock") =~ $loader;
    }
    for (my $at = $app; $loads_env && opendir(my $folder, $at); $at = dirname($at)) {
      named("$at/$_") for grep { /\A\.env(?:\.|\z)/ && -f "$at/$_" } readdir $folder;
      last if $at eq $top || $at eq "/";
    }
    my %printed;
    for my $file (sort @found) {
      next if $printed{$file}++;
      printf "%s\t%s\n", path_label($file, $app, $top), $file;
    }
    print "\tmissing $_\t", (-e $missing{$_} ? "" : $missing{$_}), "\n" for sort keys %missing;
    print "\t$unresolved: unresolved at $$ ", time, "\n" if defined $unresolved;' "$(outside_reads)" "$GATE_LIB" \
    "$(git rev-parse --show-toplevel)" "$(packages_home npm "$PWD")" "${LEFT_OUT[@]+"${LEFT_OUT[@]}"}"
}

OUTSIDE_LIST="$(tmp_dir bin-lib-outside)/list"
outside_inputs() {
  local list files path
  if [ "${1:-}" = again ]; then
    list="$(<"$OUTSIDE_LIST")"
    [[ "$list" != *": unresolved at "* ]] || return 1
    while IFS= read -r path; do
      [ -z "$path" ] || [ ! -e "$path" ] || return 1
    done <<<"$(awk -F '\t' '$1 == "" { print $3 }' "$OUTSIDE_LIST")"
  else
    list="$(outside_list)" || return 1
    printf '%s\n' "$list" >"$OUTSIDE_LIST"
  fi
  [ -n "$list" ] || return 0
  printf '%s\n' "$list" | awk -F '\t' '$1 == "" { print "outside " $2 }'
  files="$(printf '%s\n' "$list" | awk -F '\t' '$1 != ""')"
  [ -n "$files" ] || return 0
  paste -d ' ' <(printf '%s\n' "$files" | cut -f1 | sed 's/^/outside /') \
    <(printf '%s\n' "$files" | cut -f2 | git hash-object --no-filters --stdin-paths)
}

tree_fingerprint() {
  local prefix
  prefix="$(git rev-parse --show-prefix)" || return
  printf 'app %s\n' "$prefix"
  if [ "${ROOT_APP:-0}" = 1 ]; then
    leave_out
    content_tree "${LEFT_OUT[@]}" || return
  else
    content_tree || return
    gate_fingerprint || return
  fi
  ancestor_configs || return
  tool_inputs || return
  local -x OTHER_CHECKOUTS
  OTHER_CHECKOUTS="$(other_checkouts)" || return
  config_chains || return
  outside_inputs "${1:-}"
}

tree_hash() {
  local sum
  sum="$(tree_fingerprint "${1:-}" | { sha256sum 2>/dev/null || shasum -a 256; })" || return
  printf '%s\n' "${sum%% *}"
}
