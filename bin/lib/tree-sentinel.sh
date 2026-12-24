#!/usr/bin/env bash

GATE_LIB="${BASH_SOURCE[0]%/*}"
[ "$GATE_LIB" != "${BASH_SOURCE[0]}" ] || GATE_LIB=.
GATE_DRIVER="${BASH_SOURCE[1]%/*}"
[ "$GATE_DRIVER" != "${BASH_SOURCE[1]}" ] || GATE_DRIVER=.
# shellcheck source=apps.sh
. "${GATE_LIB:-/}/apps.sh"
# shellcheck source=tmp.sh
. "${GATE_LIB:-/}/tmp.sh"
# shellcheck source=workspace.sh
. "${GATE_LIB:-/}/workspace.sh"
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
  _typescript | _svelte)
    ANCESTOR_NAMES=(.gitattributes eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts
      eslint.config.cts .nvmrc package.json package.yaml .editorconfig .prettierrc .prettierrc.json .prettierrc.yaml
      .prettierrc.yml .prettierrc.json5 .prettierrc.js .prettierrc.mjs .prettierrc.cjs .prettierrc.ts .prettierrc.mts
      .prettierrc.cts .prettierrc.toml prettier.config.js prettier.config.mjs prettier.config.cjs prettier.config.ts
      prettier.config.mts prettier.config.cts)
    ;;
  _javascript)
    ANCESTOR_NAMES=(.nvmrc package.json biome.json biome.jsonc .biome.json .biome.jsonc .editorconfig .c8rc
      .c8rc.json .nycrc .nycrc.json .mocharc.cjs .mocharc.js .mocharc.mjs .mocharc.yaml .mocharc.yml .mocharc.jsonc
      .mocharc.json)
    ;;
  _python)
    ANCESTOR_NAMES=(.python-version pyproject.toml ruff.toml .ruff.toml uv.toml pytest.ini .pytest.ini pytest.toml .pytest.toml
      tox.ini setup.cfg mypy.ini .mypy.ini conftest.py)
    ;;
  _rails) ANCESTOR_NAMES=(.rubocop.yml) ;;
esac
[ "${GATE_DRIVER##*/}" != _svelte ] ||
  ANCESTOR_NAMES+=(svelte.config.js svelte.config.mjs svelte.config.cjs svelte.config.ts svelte.config.mts)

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
      .venv/* | node_modules/* | target/* | .build/*) continue ;;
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
  dir="$(tmp_dir bin-lib-tree-sentinel)"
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
    _typescript | _svelte) [ ! -f tsconfig.json ] || extends_chain tsconfig.json ;;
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

uv_lock_of() {
  local top dir
  top="$(git rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || top=""
  dir="$(cd "$(packages_home uv "$PWD")" && pwd -P)"
  while [ -n "$dir" ]; do
    if [ -f "$dir/uv.lock" ]; then
      printf '%s\n' "$dir/uv.lock"
      return 0
    fi
    [ "$dir" != "$top" ] || return 0
    dir="${dir%/*}"
  done
}

python_seeds() {
  local lock python
  lock="$(uv_lock_of)"
  [ -n "$lock" ] || return 0
  if ! python="$(uv python find '>=3.11' 2>/dev/null)"; then
    python="$(command -v python3)" || {
      printf 'unresolved\tpython3\n'
      return 0
    }
  fi
  "$python" -I - "$lock" "$(pwd -P)" <<'PY' 2>/dev/null || printf 'unresolved\tuv.lock\n'
import os
import sys
import tomllib

lock, app = sys.argv[1], os.path.realpath(sys.argv[2])
base = os.path.dirname(lock)
with open(lock, "rb") as handle:
    packages = tomllib.load(handle).get("package", [])


def where(package):
    source = package.get("source", {})
    for key in ("editable", "path", "directory", "virtual"):
        if key in source:
            return os.path.realpath(os.path.join(base, source[key]))
    return None


named = {}
for package in packages:
    named.setdefault(package.get("name"), []).append(package)
queue = [package for package in packages if where(package) == app]
seen = set()
while queue:
    package = queue.pop()
    if id(package) in seen:
        continue
    seen.add(id(package))
    found = where(package)
    if found and found != app and not found.startswith(app + os.sep):
        print(f"path\t{found}")
    wanted = list(package.get("dependencies", []))
    for group in ("optional-dependencies", "dev-dependencies"):
        for items in package.get(group, {}).values():
            wanted.extend(items)
    for item in wanted:
        queue.extend(named.get(item.get("name"), []))
print(f"path\t{lock}")
print(f"path\t{os.path.join(base, 'pyproject.toml')}")
PY
}

rails_seeds() {
  [ -f Gemfile.lock ] || return 0
  BUNDLE_GEMFILE="$PWD/Gemfile" ruby -rbundler - <<'RB' 2>/dev/null || printf 'unresolved\tGemfile.lock\n'
lock = Bundler::LockfileParser.new(Bundler.read_file("Gemfile.lock"))
lock.sources.each do |source|
  local = [Bundler::Source::Path, Bundler::Source::Gemspec].include?(source.class)
  puts "path\t#{File.expand_path(source.path.to_s, Dir.pwd)}" if local
end
RB
}

typescript_seeds() {
  local listed
  if listed="$("$(node_bin tsc)" --listFilesOnly -p tsconfig.json 2>/dev/null)"; then
    printf '%s\n' "$listed" | sed 's/^/path\t/'
  else
    printf 'unresolved\ttsc\n'
  fi
}

outside_seeds() {
  case "$1" in
    _python) python_seeds ;;
    _rails) rails_seeds ;;
    _typescript) typescript_seeds ;;
    _svelte) [ ! -f tsconfig.json ] || typescript_seeds ;;
  esac
}

outside_list() {
  outside_seeds "$1" | perl -MCwd=abs_path -MFile::Basename=dirname -MFile::Find -MFile::Spec -MJSON::PP -e '
    use strict;
    use warnings;
    my ($driver) = @ARGV;
    my $app = abs_path(".");
    my (%seen, %scanned, @found, $unresolved);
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
    while (my $seed = <STDIN>) {
      chomp $seed;
      my ($kind, $path) = split /\t/, $seed, 2;
      next unless defined $path && length $path;
      if ($kind eq "unresolved") {
        $unresolved = $path;
      } else {
        note($path);
      }
    }
    if ($driver eq "_typescript" || $driver eq "_svelte" || $driver eq "_javascript") {
      my $top = abs_path($ARGV[1]) // $app;
      for (my $at = abs_path($ARGV[2]) // $app; ; $at = dirname($at)) {
        my $lock = "$at/package-lock.json";
        if (-f $lock) {
          note($lock);
          my $data = eval { JSON::PP->new->decode(slurp($lock)) };
          if (ref $data eq "HASH" && ref $data->{packages} eq "HASH") {
            for my $key (keys %{ $data->{packages} }) {
              my $entry = $data->{packages}{$key};
              note(resolve($at, $key)) if length $key && $key !~ m{(?:\A|/)node_modules/};
              note(resolve($at, $entry->{resolved}))
                if ref $entry eq "HASH" && $entry->{link} && defined $entry->{resolved};
            }
          } else {
            $unresolved = "package-lock.json";
          }
          last;
        }
        last if $at eq $top || $at eq "/";
      }
    }
    if ($driver eq "_rust") {
      my (%packages, %loaded);
      my $load = sub {
        my ($manifest) = @_;
        return if $packages{$manifest} || $loaded{$manifest}++;
        open my $saved, ">&", \*STDERR or die "stderr: $!\n";
        open STDERR, ">", "/dev/null" or die "stderr: $!\n";
        my $json = "";
        if (open my $cargo, "-|", "cargo", "metadata", "--format-version", "1", "--no-deps", "--offline",
          "--manifest-path", $manifest) {
          local $/;
          $json = <$cargo> // "";
          close $cargo or $json = "";
        }
        open STDERR, ">&", $saved or die "stderr: $!\n";
        my $data = eval { JSON::PP->new->decode($json) };
        unless (ref $data eq "HASH") {
          $unresolved = $manifest;
          return;
        }
        for my $package (@{ $data->{packages} }) {
          my $path = abs_path($package->{manifest_path}) // next;
          $packages{$path} = [$package, $data->{workspace_root}];
        }
      };
      my @queue;
      for my $manifest (grep { m{(?:\A|/)Cargo\.toml\z} } @own) {
        my $real = abs_path($manifest) // next;
        $load->($real);
        push @queue, grep { inside($_) } keys %packages;
      }
      my @roots;
      while (defined(my $manifest = shift @queue)) {
        next if $scanned{$manifest}++;
        $load->($manifest);
        my ($package, $workspace) = @{ $packages{$manifest} // next };
        note("$workspace/$_") for qw(Cargo.toml Cargo.lock);
        for my $target (@{ $package->{targets} }) {
          my $source = abs_path($target->{src_path}) // next;
          next if inside($source);
          note(dirname($source));
          push @roots, $source;
        }
        for my $dependency (@{ $package->{dependencies} }) {
          next unless defined $dependency->{path};
          note($dependency->{path});
          push @queue, abs_path("$dependency->{path}/Cargo.toml") // next;
        }
      }
      my @sources = (grep({ /\.rs\z/ } @own, @found), @roots);
      my %read;
      while (defined(my $source = shift @sources)) {
        my $real = abs_path($source) // next;
        next if $read{$real}++;
        my $dir = dirname($real);
        my $text = slurp($real);
        while ($text =~ /#\s*\[\s*path\s*=\s*"([^"]+)"|\binclude(?:_str|_bytes)?!\s*\(\s*"([^"]+)"/g) {
          my $file = resolve($dir, $1 // $2);
          next unless -f $file;
          my $before = @found;
          note($file);
          if ($file =~ /\.rs\z/) {
            (my $children = $file) =~ s/\.rs\z//;
            note($file =~ m{(?:\A|/)mod\.rs\z} ? dirname($file) : $children);
            push @sources, $file, grep { /\.rs\z/ } @found[$before .. $#found];
          }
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
    }
    print "\t$unresolved: unresolved at $$ ", time, "\n" if defined $unresolved;' "$1" \
    "$(git rev-parse --show-toplevel 2>/dev/null || pwd -P)" "$(packages_home npm "$PWD")"
}

outside_inputs() {
  local list files
  list="$(outside_list "${GATE_DRIVER##*/}")" || return 1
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
