#!/usr/bin/env bash

GATE_LIB="${BASH_SOURCE[0]%/*}"
[ "$GATE_LIB" != "${BASH_SOURCE[0]}" ] || GATE_LIB=.
GATE_DRIVER="${BASH_SOURCE[1]%/*}"
[ "$GATE_DRIVER" != "${BASH_SOURCE[1]}" ] || GATE_DRIVER=.
# shellcheck source=apps.sh
. "${GATE_LIB:-/}/apps.sh"
GATE_LIB="$(cd "${GATE_LIB:-/}" && pwd)"
GATE_DRIVER="$(cd "${GATE_DRIVER:-/}" && pwd)"

gate_fingerprint() {
  local f base="${GATE_LIB%/*}" driver files=()
  driver="${GATE_DRIVER#"$base"}"
  driver="${driver#/}"
  while IFS= read -r -d '' f; do
    [ -f "$base/$f" ] && files+=("$f")
  done < <(git -C "$base" ls-files -z --cached --others --exclude-standard -- "${GATE_LIB#"$base"/}" \
    "${driver:-.}" | LC_ALL=C sort -zu)
  [ "${#files[@]}" -gt 0 ] || return 0
  paste -d ' ' <(printf '%s\n' "${files[@]}") <(cd "$base" && git hash-object -- "${files[@]}")
}

GATE_PRINT=""
[ "${ROOT_APP:-0}" = 1 ] || GATE_PRINT="$(gate_fingerprint)"

ANCESTOR_NAMES=()
case "${GATE_DRIVER##*/}" in
  _shell | bin) ANCESTOR_NAMES=(.shellcheckrc shellcheckrc) ;;
  _ios) ANCESTOR_NAMES=(.swift-format) ;;
  _rust) ANCESTOR_NAMES=(rustfmt.toml .rustfmt.toml clippy.toml .clippy.toml .cargo/config.toml .cargo/config) ;;
  _typescript)
    ANCESTOR_NAMES=(eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts
      eslint.config.cts package.json package.yaml .editorconfig .prettierrc .prettierrc.json .prettierrc.yaml
      .prettierrc.yml .prettierrc.json5 .prettierrc.js .prettierrc.mjs .prettierrc.cjs .prettierrc.ts .prettierrc.mts
      .prettierrc.cts .prettierrc.toml prettier.config.js prettier.config.mjs prettier.config.cjs prettier.config.ts
      prettier.config.mts prettier.config.cts)
    ;;
  _javascript)
    ANCESTOR_NAMES=(biome.json biome.jsonc .biome.json .biome.jsonc .editorconfig .c8rc .c8rc.json .nycrc .nycrc.json)
    ;;
  _python)
    ANCESTOR_NAMES=(pyproject.toml ruff.toml .ruff.toml uv.toml pytest.ini .pytest.ini pytest.toml .pytest.toml
      tox.ini setup.cfg mypy.ini .mypy.ini conftest.py)
    ;;
  _rails) ANCESTOR_NAMES=(.rubocop.yml) ;;
esac

CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME:-}/.config}"
MAC_CONFIG="${HOME:-}/Library/Application Support"
HOME_CONFIGS=()
case "${GATE_DRIVER##*/}" in
  _shell | bin) HOME_CONFIGS=("${HOME:-}/.shellcheckrc" "$CONFIG_HOME/shellcheckrc") ;;
  _rust)
    HOME_CONFIGS=("${HOME:-}/rustfmt.toml" "${HOME:-}/.rustfmt.toml" "$CONFIG_HOME/rustfmt/rustfmt.toml"
      "$CONFIG_HOME/rustfmt/.rustfmt.toml" "$MAC_CONFIG/rustfmt/rustfmt.toml" "$MAC_CONFIG/rustfmt/.rustfmt.toml"
      "${CARGO_HOME:-${HOME:-}/.cargo}/config.toml" "${CARGO_HOME:-${HOME:-}/.cargo}/config")
    ;;
  _python)
    HOME_CONFIGS=("$CONFIG_HOME/ruff/ruff.toml" "$CONFIG_HOME/ruff/.ruff.toml" "$CONFIG_HOME/ruff/pyproject.toml"
      "$MAC_CONFIG/ruff/ruff.toml" "$MAC_CONFIG/ruff/.ruff.toml" "$MAC_CONFIG/ruff/pyproject.toml"
      "$CONFIG_HOME/mypy/config" "${HOME:-}/.config/mypy/config" "${HOME:-}/.mypy.ini")
    ;;
  _rails) HOME_CONFIGS=("${HOME:-}/.rubocop.yml" "$CONFIG_HOME/rubocop/config.yml") ;;
esac

home_configs() {
  local path sum
  for path in "${HOME_CONFIGS[@]+"${HOME_CONFIGS[@]}"}"; do
    [ -f "$path" ] || continue
    sum="$(git hash-object --no-filters -- "$path")" || return 1
    printf 'home %s %s\n' "$path" "$sum"
  done
}

tool_inputs() {
  local tool listing path real package
  case "${GATE_DRIVER##*/}" in
    _shell) set -- shellcheck shfmt ;;
    bin) set -- shellcheck shfmt markdownlint-cli2 ;;
    *) set -- ;;
  esac
  [ -z "${TOOLCHAIN_VERSION:-}" ] || printf 'toolchain %s\n' "$TOOLCHAIN_VERSION"
  [ "$#" -gt 0 ] || return 0
  for tool in "$@"; do
    path="$(command -v "$tool")" || continue
    real="$(perl -MCwd=abs_path -e 'print abs_path($ARGV[0]) // $ARGV[0]' "$path")"
    case "$real" in
      */markdownlint-cli2/*) package="${real%/markdownlint-cli2/*}/markdownlint-cli2/package.json" ;;
      *) package="" ;;
    esac
    if [ -n "$package" ] && [ -f "$package" ]; then
      printf 'tool %s %s\n' "$tool" "$(git hash-object --no-filters -- "$package")"
    elif [ "$tool" = markdownlint-cli2 ]; then
      printf 'tool %s %s\n' "$tool" "$("$path" --help 2>&1 | sed -n 1p)"
    else
      printf 'tool %s %s\n' "$tool" "$("$path" --version 2>&1 | tr '\n' ' ')"
    fi
  done
  listing="$(git ls-files -z --others --ignored --exclude-standard --directory -- ':(glob)**/.shellcheckrc' \
    ':(glob)**/shellcheckrc' | tr '\0' '\n')" || return 1
  while IFS= read -r path; do
    [ -f "$path" ] || continue
    printf 'ignored %s %s\n' "$path" "$(git hash-object --no-filters -- "$path")" || return 1
  done <<<"$listing"
}

nested_configs() {
  local top="$1" main="$2" dir="${1%/*}" name sum
  while :; do
    for name in "${ANCESTOR_NAMES[@]}"; do
      [ -f "$dir/$name" ] || continue
      sum="$(git hash-object --no-filters -- "$dir/$name")" || return 1
      [ "$dir" != "$main" ] || [ ! -f "$top/$name" ] ||
        [ "$sum" != "$(git hash-object --no-filters -- "$top/$name")" ] || continue
      printf '@%s/%s %s\n' "${dir#"$main"}" "$name" "$sum"
    done
    [ "$dir" != "$main" ] || return 0
    dir="${dir%/*}"
  done
}

ancestor_configs() {
  local dir top main up="" name sum
  [ "${#ANCESTOR_NAMES[@]}" -gt 0 ] || return 0
  dir="$(pwd -P)"
  top="$(git rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || top=""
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
    up="../$up"
    for name in "${ANCESTOR_NAMES[@]+"${ANCESTOR_NAMES[@]}"}"; do
      [ -f "$dir/$name" ] || continue
      sum="$(git hash-object --no-filters -- "$dir/$name")" || return 1
      printf '%s%s %s\n' "$up" "$name" "$sum"
    done
  done
}

untracked_kept() {
  local path name skip
  while IFS= read -r -d '' path; do
    [ -f "$path" ] || [ -L "$path" ] || continue
    case "$path" in
      .flow-states/* | .venv/* | node_modules/* | target/* | .build/*) continue ;;
    esac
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
  dir="$(mktemp -d "${TMPDIR:-/tmp}/bin-lib-tree-sentinel.XXXXXX")"
  trap 'rm -rf "$dir"' EXIT
  trap 'exit 130' INT TERM HUP
  real="$(git rev-parse --path-format=absolute --git-path index)" || rc=$?
  [ "$rc" -ne 0 ] || [ ! -f "$real" ] || cp "$real" "$dir/index" || rc=$?
  prefix="$(git rev-parse --show-prefix)" || rc=$?
  if [ "$rc" -eq 0 ]; then
    GIT_INDEX_FILE="$dir/index" git add -u &&
      git ls-files -z --others --exclude-standard -- . | untracked_kept "$@" |
      GIT_INDEX_FILE="$dir/index" git update-index --add -z --stdin &&
      GIT_INDEX_FILE="$dir/index" git rm -r -q --cached --ignore-unmatch -- ':(glob)**/.ci-timeout' "$@" &&
      tree="$(GIT_INDEX_FILE="$dir/index" git write-tree ${prefix:+"--prefix=$prefix"})" || rc=$?
  fi
  rm -rf "$dir"
  trap - EXIT INT TERM HUP
  [ "$rc" -eq 0 ] || return "$rc"
  printf '%s\n' "$tree"
}

root_app_fingerprint() {
  local d path excludes=()
  for d in ./*/; do
    [ -d "$d" ] || continue
    if is_app_dir "$d"; then
      d="${d%/}"
      excludes+=("${d#./}")
    fi
  done
  while IFS= read -r -d '' path; do
    excludes+=("$path")
  done < <(git ls-files -z --cached --others --exclude-standard -- ':(glob).claude/**/*.md' ':(glob)checks/**/*.md')
  content_tree "${excludes[@]+"${excludes[@]}"}" CLAUDE.md README.md
}

extends_chain() {
  local path
  while IFS= read -r path; do
    printf 'extends %s %s\n' "$path" "$(git hash-object --no-filters -- "$path")" || return 1
  done < <(perl -MJSON::PP -MCwd=abs_path -e '
    my @queue = @ARGV;
    my %start = map { $_ => 1 } @ARGV;
    my %seen;
    sub resolve {
      my ($dir, $spec) = @_;
      my @tries = $spec =~ m{\A(?:\.\.?/|/)} ? ($spec =~ m{\A/} ? $spec : "$dir/$spec") : ();
      unless (@tries) {
        for (my $up = $dir; ; $up = "$up/..") {
          push @tries, "$up/node_modules/$spec";
          last if abs_path($up) eq "/" || @tries > 64;
        }
      }
      for my $try (@tries) {
        for my $file ($try, "$try.json", "$try/tsconfig.json") {
          return $file if -f $file;
        }
      }
      return;
    }
    while (defined(my $file = shift @queue)) {
      my $real = abs_path($file) // next;
      next if $seen{$real}++;
      open my $fh, "<", $file or next;
      my $text = do { local $/; <$fh> };
      close $fh;
      print "$file\n" unless $start{$file};
      $text =~ s/\A\xEF\xBB\xBF//;
      (my $clean = $text) =~ s{("(?:[^"\\]|\\.)*")|//[^\n]*|/\*.*?\*/}{defined $1 ? $1 : ""}gse;
      $clean =~ s/,(\s*[}\]])/$1/g;
      my $data = eval { JSON::PP->new->decode($clean) };
      next unless ref $data eq "HASH" && defined $data->{extends};
      my $dir = $file =~ m{\A(.*)/} ? $1 : ".";
      for my $parent (ref $data->{extends} eq "ARRAY" ? @{ $data->{extends} } : ($data->{extends})) {
        next unless defined $parent && !ref $parent;
        my $next = resolve($dir, $parent);
        push @queue, $next if defined $next;
      }
    }' "$@")
}

config_chains() {
  local dir rcs=() name
  case "${GATE_DRIVER##*/}" in
    _typescript) [ ! -f tsconfig.json ] || extends_chain tsconfig.json ;;
    _javascript)
      dir="$PWD"
      while [ -n "$dir" ]; do
        for name in .c8rc .c8rc.json .nycrc .nycrc.json; do
          [ ! -f "$dir/$name" ] || rcs+=("$dir/$name")
        done
        [ "${#rcs[@]}" -eq 0 ] || break
        dir="${dir%/*}"
      done
      [ "${#rcs[@]}" -eq 0 ] || extends_chain "${rcs[@]}"
      ;;
  esac
}

outside_list() {
  perl -MCwd=abs_path -MFile::Basename=dirname -MFile::Find -MFile::Spec -e '
    use strict;
    use warnings;
    my ($driver) = @ARGV;
    my $app = abs_path(".");
    my (%seen, %scanned, @found);
    sub inside {
      my ($path) = @_;
      return $path eq $app || index($path, "$app/") == 0;
    }
    sub git_files {
      my ($dir) = @_;
      open my $saved, ">&", \*STDERR or die "stderr: $!\n";
      open STDERR, ">", "/dev/null" or die "stderr: $!\n";
      my @files;
      if (open my $git, "-|", "git", "-C", $dir, "ls-files", "-z", "--cached", "--others", "--exclude-standard") {
        local $/ = "\0";
        while (my $file = <$git>) {
          chomp $file;
          push @files, "$dir/$file";
        }
        close $git or @files = ();
      }
      open STDERR, ">&", $saved or die "stderr: $!\n";
      return @files;
    }
    sub note {
      my ($path) = @_;
      my $real = abs_path($path);
      return unless defined $real && -e $real;
      return if inside($real) || $seen{$real}++;
      if (-d $real) {
        my @files = git_files($real);
        unless (@files) {
          find({ no_chdir => 1, wanted => sub {
            if (-d $_ && m{/(?:\.git|target|\.build|node_modules)\z}) {
              $File::Find::prune = 1;
              return;
            }
            push @files, $_ if -f $_;
          } }, $real);
        }
        push @found, grep { -f $_ && !-l $_ } @files;
      } elsif (-f $real) {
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
    my @own = git_files(".");
    for my $file (@own) {
      note($file) if -l $file;
    }
    my $quoted = qr/(?:"([^"]+)"|\x27([^\x27]+)\x27)/;
    if ($driver eq "_rust") {
      my @queue = grep { m{(?:\A|/)Cargo\.toml\z} } @own;
      while (defined(my $manifest = shift @queue)) {
        my $real = abs_path($manifest) // next;
        next if $scanned{$real}++;
        my $dir = dirname($real);
        my $table = "";
        my $text = slurp($real);
        unless (inside($real)) {
          my @up = $text =~ /^\s*workspace\s*=\s*$quoted/m;
          my $root = @up ? resolve($dir, $up[0] // $up[1]) : undef;
          for (my $at = dirname($dir); !defined $root && $at ne "/" && $at ne "."; $at = dirname($at)) {
            $root = $at if slurp("$at/Cargo.toml") =~ /^\s*\[workspace\]/m;
          }
          if (defined $root && -f "$root/Cargo.toml") {
            note("$root/Cargo.toml");
            push @queue, "$root/Cargo.toml";
          }
        }
        for my $line (split /\n/, $text) {
          $line =~ s/\A\s+//;
          if ($line =~ /\A\[\[?\s*([^\]]+?)\s*\]\]?/) {
            $table = $1;
            next;
          }
          next if $table =~ /\A(?:lib|bin|test|example|bench|package)\z/;
          while ($line =~ /(?:\bpath|"path"|\x27path\x27)\s*=\s*$quoted/g) {
            my $dep = resolve($dir, $1 // $2);
            next unless -f "$dep/Cargo.toml";
            note($dep);
            push @queue, "$dep/Cargo.toml";
          }
        }
      }
      my @sources = grep { /\.rs\z/ } @own, @found;
      my %read;
      while (defined(my $source = shift @sources)) {
        my $real = abs_path($source) // next;
        next if $read{$real}++;
        my $dir = dirname($real);
        my $text = slurp($real);
        while ($text =~ /#\s*\[\s*path\s*=\s*"([^"]+)"|\binclude(?:_str|_bytes)?!\s*\(\s*"([^"]+)"/g) {
          my $file = resolve($dir, $1 // $2);
          next unless -f $file;
          note($file);
          push @sources, $file if $file =~ /\.rs\z/;
        }
      }
    }
    if ($driver eq "_ios") {
      my @queue = grep { m{(?:\A|/)Package\.swift\z} } @own;
      my @projects = grep { m{\.xcodeproj/project\.pbxproj\z} } @own;
      for my $space (grep { m{\.xcworkspace/contents\.xcworkspacedata\z} } @own) {
        my $base = dirname(dirname(abs_path($space) // next));
        my $text = slurp($space);
        while ($text =~ /\blocation\s*=\s*"(?:group|container|absolute):([^"]+)"/g) {
          my $ref = resolve($base, $1);
          next unless -e $ref;
          note($ref);
          push @queue, "$ref/Package.swift" if -f "$ref/Package.swift";
          push @projects, "$ref/project.pbxproj" if -f "$ref/project.pbxproj";
        }
      }
      for my $project (@projects) {
        my $base = dirname(dirname(abs_path($project) // next));
        my $text = slurp($project);
        while ($text =~ /\b(relativePath|path)\s*=\s*(?:"([^"]+)"|([^;\s]+))\s*;/g) {
          my ($key, $value) = ($1, $2 // $3);
          next if $key eq "path" && $value !~ m{\A(?:\.\./|/)};
          my $dep = resolve($base, $value);
          next unless -e $dep;
          note($dep);
          push @queue, "$dep/Package.swift" if -f "$dep/Package.swift";
        }
      }
      while (defined(my $manifest = shift @queue)) {
        my $real = abs_path($manifest) // next;
        next if $scanned{$real}++;
        my $dir = dirname($real);
        my $text = slurp($real);
        while ($text =~ /\.package\s*\(\s*(?:name\s*:\s*"[^"]*"\s*,\s*)?path\s*:\s*"([^"]+)"/g) {
          my $dep = resolve($dir, $1);
          next unless -d $dep;
          note($dep);
          push @queue, "$dep/Package.swift" if -f "$dep/Package.swift";
        }
      }
    }
    if ($driver eq "_shell") {
      my $wrap = sub {
        my $token = shift;
        return qr/"?(?:$token|\$\(\s*(?:realpath|readlink\s+-f)(?:\s+--)?\s+"?$token"?\s*\))"?/;
      };
      my $entry = $wrap->(qr/\$(?:0|\{0\})/);
      my $own = $wrap->(qr/\$(?:\{BASH_SOURCE(?:\[0\])?\}|BASH_SOURCE)/);
      my $from_entry = qr/\$\(\s*dirname(?:\s+--)?\s+$entry\s*\)|\$\{0%\/\*\}/;
      my $from_own = qr/\$\(\s*dirname(?:\s+--)?\s+$own\s*\)|\$\{BASH_SOURCE(?:\[0\])?%\/\*\}/;
      my $here = qr/(?:$from_entry|$from_own)/;
      my $quiet = qr/(?:\s*(?:&>|>|2>)\s*\/dev\/null(?:\s*2>&1)?)?/;
      my $declare = qr/(?:(?:local|declare|typeset|readonly|export)(?:\s+-\w+)*\s+)?/;
      my @queue = map { [$_, dirname(abs_path($_) // $_)] }
        grep { -f $_ && ($_ =~ /\.(?:sh|bash)\z/ || slurp($_) =~ /\A#![^\n]*\b(?:ba)?sh\b/) } @own;
      while (defined(my $item = shift @queue)) {
        my ($script, $start) = @$item;
        my $real = abs_path($script) // next;
        next if $scanned{"$real\0$start"}++;
        my $dir = dirname($real);
        my $text = slurp($real);
        my $base_of = sub { $_[0] =~ /\A$from_entry\z/ ? $start : $dir };
        my %vars;
        while ($text =~ /(?:\A|\n)\s*$declare(\w+)="?\$\(\s*cd(?:\s+-P)?(?:\s+--)?\s+"?($here)((?:\/[^"\s)]*)?)"?$quiet\s*(?:&&|;)\s*pwd(?:\s+-P)?\s*\)"?/g) {
          my ($name, $form, $rest) = ($1, $2, $3);
          $vars{$name} = $base_of->($form) . $rest;
        }
        while ($text =~ /(?:\A|\n)\s*$declare(\w+)="?($here)((?:\/[^"\s;)]*)?)"?\s*(?:\n|;|\z)/g) {
          my ($name, $form, $rest) = ($1, $2, $3);
          $vars{$name} = $base_of->($form) . $rest;
        }
        my @paths;
        while ($text =~ /^\s*#\s*shellcheck\s+source=(\S+)/mg) {
          push @paths, resolve($dir, $1) unless $1 eq "/dev/null";
        }
        while ($text =~ /(?:^|[;&|({]|\bthen|\bdo|\belse)[ \t]*(?:source|\.)[ \t]+((?:"[^"\n]*"|\x27[^\x27\n]*\x27|[^\s"\x27;&|])+)/mg) {
          (my $word = $1) =~ tr/"\x27//d;
          if ($word =~ s/\A($here)\///) {
            my $form = $1;
            push @paths, $base_of->($form) . "/$word";
          } elsif ($word =~ s/\A\$\{?(\w+)\}?\///) {
            push @paths, "$vars{$1}/$word" if defined $vars{$1};
            next;
          } elsif ($word !~ /[\$`]/) {
            push @paths, resolve($dir, $word), resolve($start, $word);
          }
        }
        for my $file (@paths) {
          next if $file =~ /[\$`]/ || !-f $file;
          note($file);
          push @queue, [$file, $start];
        }
      }
    }
    my %printed;
    for my $file (sort @found) {
      next if $printed{$file}++;
      printf "%s\t%s\n", File::Spec->abs2rel($file, $app), $file;
    }' "$@"
}

outside_inputs() {
  local list
  list="$(outside_list "${GATE_DRIVER##*/}")" || return 1
  [ -n "$list" ] || return 0
  paste -d ' ' <(printf '%s\n' "$list" | cut -f1 | sed 's/^/outside /') \
    <(printf '%s\n' "$list" | cut -f2 | git hash-object --no-filters --stdin-paths)
}

tree_fingerprint() {
  if [ "${ROOT_APP:-0}" = 1 ]; then
    root_app_fingerprint || return
  else
    content_tree || return
    [ -z "$GATE_PRINT" ] || printf '%s\n' "$GATE_PRINT"
  fi
  ancestor_configs || return
  home_configs || return
  tool_inputs || return
  config_chains || return
  outside_inputs
}

tree_hash() {
  local sum
  if command -v sha256sum >/dev/null 2>&1; then
    sum="$(tree_fingerprint | sha256sum)" || return
  else
    sum="$(tree_fingerprint | shasum -a 256)" || return
  fi
  printf '%s\n' "${sum%% *}"
}
