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
# shellcheck source=imports.sh
. "${GATE_LIB:-/}/imports.sh"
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

other_checkouts() {
  local top path dir
  top="$(git rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || return 0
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
    case "$dir/" in
      "${main:-$top}"/*) up="../$up" ;;
      *) up="above/" ;;
    esac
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

LEFT_OUT=()
leave_out() {
  local d path
  LEFT_OUT=(CLAUDE.md README.md)
  for d in ./*/; do
    [ -d "$d" ] || continue
    if is_app_dir "$d"; then
      d="${d%/}"
      LEFT_OUT+=("${d#./}")
    fi
  done
  while IFS= read -r -d '' path; do
    LEFT_OUT+=("$path")
  done < <(git ls-files -z --cached --others --exclude-standard -- ':(glob).claude/**/*.md' ':(glob)checks/**/*.md')
}

extends_chain() {
  local path label
  while IFS=$'\t' read -r label path; do
    printf 'extends %s %s\n' "$label" "$(git hash-object --no-filters -- "$path")" || return 1
  done < <(perl -MJSON::PP -MCwd=abs_path -e '
    require(shift() . "/path_label.pl");
    my $app = abs_path(".");
    my $top = abs_path(shift) // $app;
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
        push @tries, "$dir/$spec";
      }
      for my $try (@tries) {
        for my $file ($try, "$try.json", "$try/tsconfig.json") {
          return $file if -f $file && !foreign($file, $top);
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
      print path_label($file, $app, $top), "\t$file\n" unless $start{$file};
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
    }' "$GATE_LIB" "$(git rev-parse --show-toplevel 2>/dev/null || pwd -P)" "$@")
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
      while IFS= read -r name; do
        rcs+=("$name")
      done < <(
        git ls-files --cached --others --exclude-standard -- ':(glob)**/biome.json' ':(glob)**/biome.jsonc' \
          ':(glob)**/.biome.json' ':(glob)**/.biome.jsonc' "${LEFT_OUT[@]+"${LEFT_OUT[@]/#/:(exclude,literal)}"}"
        configs_above biome.json biome.jsonc .biome.json .biome.jsonc
      )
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
    if found and found != app:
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

rubocop_seeds() {
  local path configs=() leaving='\.\./|<%|://|["'"'"'[:space:][][~/]'
  while IFS= read -r path; do
    [ ! -f "$path" ] || configs+=("$path")
  done < <(
    git ls-files --cached --others --exclude-standard -- ':(glob)**/*.yml' "${LEFT_OUT[@]+"${LEFT_OUT[@]/#/:(exclude,literal)}"}"
    configs_above .rubocop.yml
  )
  [ "${ROOT_APP:-0}" != 1 ] || leaving=.
  [ "${#configs[@]}" -gt 0 ] || return 0
  path="$(grep -lE '^(inherit_from|require|plugins):' -- "${configs[@]}" | tr '\n' '\0' | xargs -0 grep -E "$leaving" /dev/null)" || true
  [ -n "$path" ] || return 0
  BUNDLE_GEMFILE="$PWD/Gemfile" bundle exec ruby - "${configs[@]}" <<'RB' 2>/dev/null || printf 'unresolved\t.rubocop.yml\n'
require "rubocop"

module Reads
  def self.opened = @opened ||= []

  def load_yaml_configuration(path)
    Reads.opened << path
    config = super
    pinned = Gem.path.any? { |folder| path.start_with?("#{File.realpath(folder)}/", "#{folder}/") if File.directory?(folder) }
    unless pinned
      puts "input\t#{path}"
      features = Array(config["require"]) + Array(config["plugins"])
      features.grep(%r{\A\.{0,2}/}).each do |feature|
        file = File.expand_path(feature, File.dirname(path))
        puts "input\t#{file.end_with?(".rb") ? file : "#{file}.rb"}"
      end
    end
    config
  end
end

RuboCop::ConfigLoader.singleton_class.prepend(Reads)
LEAVING = ENV.fetch("ROOT_APP", "0") == "1" ? // : %r{\.\./|<%|://|["'\s\[][~/]}
ARGV.each do |path|
  next unless File.basename(path) == ".rubocop.yml"

  Reads.opened.replace([path])
  RuboCop::ConfigLoader.load_file(File.expand_path(path), check: false)
rescue StandardError, LoadError
  leaves = Reads.opened.any? do |file|
    File.file?(file) ? File.read(file).match?(LEAVING) : !File.expand_path(file).start_with?("#{Dir.pwd}/")
  end
  puts "unresolved\t#{path}" if leaves
end
RB
}

rails_seeds() {
  rubocop_seeds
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
    [[ "$listed" == *"error TS18003:"* ]] || printf 'unresolved\ttsc\n'
  fi
}

configs_above() {
  local dir top name
  dir="$(pwd -P)"
  top="$(git rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)" || return 0
  while [ "$dir" != "$top" ] && [ -n "$dir" ]; do
    dir="${dir%/*}"
    for name in "$@"; do
      [ ! -f "$dir/$name" ] || printf '%s\n' "$dir/$name"
    done
  done
}

import_seeds() {
  local path above=()
  while IFS= read -r path; do
    above+=("$path")
  done < <(configs_above "${ANCESTOR_NAMES[@]}")
  imported_files "${LEFT_OUT[@]+"${LEFT_OUT[@]}"}" -- "${above[@]+"${above[@]}"}" 2>/dev/null ||
    printf 'unresolved\timports\n'
}

outside_seeds() {
  case "$1" in
    _python) python_seeds ;;
    _rails) rails_seeds ;;
    _typescript) typescript_seeds ;;
    _svelte) [ ! -f tsconfig.json ] || typescript_seeds ;;
  esac
  case "$1" in
    _typescript | _svelte | _javascript) import_seeds ;;
  esac
}

outside_list() {
  outside_seeds "$1" | perl -MCwd=abs_path -MFile::Basename=basename,dirname -MFile::Find -MFile::Spec -MJSON::PP \
    -MText::ParseWords=quotewords -e '
    use strict;
    use warnings;
    my ($driver, $lib, $above, $packages, @left_out) = @ARGV;
    require "$lib/path_label.pl";
    my %left_out = map { $_ => 1 } @left_out;
    my $app = abs_path(".");
    my $top = abs_path($above) // $app;
    my (%seen, %scanned, @found, %missing, $unresolved);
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
      if (open my $git, "-|", "git", "-C", $dir, "ls-files", "-z", "--cached", "--others", "--exclude-standard") {
        local $/ = "\0";
        while (my $file = <$git>) {
          chomp $file;
          push @files, "$dir/$file" unless $file =~ m{(?:\A|/)\.ci-timeout\z};
        }
        close $git or @files = ();
      }
      open STDERR, ">&", $saved or die "stderr: $!\n";
      return map { !-e "$_/.git" ? $_ : foreign($_, $top) ? () : git_files(s{/\z}{}r) } @files;
    }
    sub note {
      my ($path) = @_;
      my $real = abs_path($path);
      return unless defined $real && -e $real;
      return if hashed_already($real) || foreign($real, $top) || $seen{$real}++;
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
        push @found, grep { -f $_ && !-l $_ && !m{/\.ci-timeout\z} } @files;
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
    sub may_leave {
      my ($file, $from) = @_;
      my $base = abs_path($from // dirname($file)) // return 1;
      return 1 unless inside($base);
      my $text = slurp($file);
      my $depth = () = substr("$base/", length $app) =~ m{/}g;
      my $climbs = () = $text =~ /\.\.(?![.\w])/g;
      return 1 if $climbs >= $depth || $text =~ m{(?:["\x27=\s]|\A)(?:~/|/\w)|\$\{?\w};
      return !!grep { index($text, basename($_)) >= 0 } @left_out;
    }
    my @own = grep { !left_out(substr $_, 2) } git_files(".");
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
    if ($driver eq "_typescript" || $driver eq "_svelte" || $driver eq "_javascript") {
      for (my $at = abs_path($packages) // $app; ; $at = dirname($at)) {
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
    if ($driver eq "_python") {
      require "$lib/toml.pl";
      my @queue = grep { m{/(?:pyproject|\.?ruff)\.toml\z} } @own;
      for (my $at = $app; $at ne $top && $at ne "/";) {
        $at = dirname($at);
        push @queue, grep { -f $_ } map { "$at/$_" } qw(pyproject.toml ruff.toml .ruff.toml);
      }
      while (defined(my $config = shift @queue)) {
        my $real = abs_path($config) // next;
        next if $scanned{$real}++ || slurp($real) !~ /\bextend\b/;
        my $key = $real =~ m{/pyproject\.toml\z} ? "tool.ruff.extend" : "extend";
        my @entries = eval { toml_file($real) };
        $unresolved = $config if !@entries && may_leave($real);
        for my $entry (grep { join(".", @{ $_->{path} }) eq $key } @entries) {
          (my $path = $entry->{value}) =~ s{\A~(?=/)}{\$HOME};
          $path =~ s/\$(?:\{(\w+)\}|(\w+))/$ENV{$1 \/\/ $2} \/\/ ""/ge;
          my $parent = resolve(dirname($real), $path);
          named($parent);
          push @queue, $parent if -f $parent && !foreign($parent, $top);
        }
      }
    }
    if ($driver eq "_rust") {
      require "$lib/rust_reads.pl";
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
          $unresolved = $manifest if may_leave($manifest) || slurp($manifest) =~ /\bworkspace\s*=/;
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
          next if hashed_already($source) || foreign($source, $top);
          note(dirname($source));
          push @roots, $source;
        }
        for my $dependency (@{ $package->{dependencies} }) {
          next unless defined $dependency->{path};
          note($dependency->{path});
          push @queue, abs_path("$dependency->{path}/Cargo.toml") // next unless foreign($dependency->{path}, $top);
        }
      }
      my @sources = (grep({ /\.rs\z/ } @own, @found), @roots);
      my (%read, %templates);
      while (defined(my $source = shift @sources)) {
        my $real = abs_path($source) // next;
        next if $read{$real}++;
        my $dir = dirname($real);
        my $text = slurp($real);
        next unless $text =~ /\binclude|\bpath\b/;
        my $home = $dir;
        $home = dirname($home) until -f "$home/Cargo.toml" && !foreign($home, $top) || $home eq "/";
        my ($unknown, $partial, @paths) = rust_reads($text, $home);
        $unresolved = $real if $unknown;
        $templates{$_} = 1 for @$partial;
        for my $path (@paths) {
          my $file = resolve($dir, $path);
          next unless -f $file && !foreign($file, $top);
          my $before = @found;
          note($file);
          if ($file =~ /\.rs\z/) {
            (my $children = $file) =~ s/\.rs\z//;
            note($file =~ m{(?:\A|/)mod\.rs\z} ? dirname($file) : $children);
            push @sources, $file, grep { /\.rs\z/ } @found[$before .. $#found];
          }
        }
      }
      for my $source (%templates ? keys %read : ()) {
        my @strings = rust_strings(slurp($source));
        note($_) for grep { m{/\z} ? -d $_ && index(abs_path($_) // "", "$top/") == 0 : -f $_ } map { resolve(dirname($source), $_) } map { rust_filled($_, @strings) } keys %templates;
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
          next unless -e $ref && !foreign($ref, $top);
          note($ref);
          push @queue, "$ref/Package.swift" if -f "$ref/Package.swift";
          push @projects, "$ref/project.pbxproj" if -f "$ref/project.pbxproj";
        }
      }
      for my $project (@projects) {
        my $base = dirname(dirname(abs_path($project) // next));
        my $data;
        if (open my $plist, "-|", "plutil", "-convert", "json", "-o", "-", abs_path($project)) {
          $data = eval { JSON::PP->new->decode(do { local $/; <$plist> }) };
          close $plist;
        }
        my $objects = ref $data eq "HASH" ? $data->{objects} : undef;
        unless (ref $objects eq "HASH") {
          $unresolved = $project if may_leave($project, $base);
          next;
        }
        my %parent;
        for my $id (keys %$objects) {
          $parent{$_} = $id for @{ $objects->{$id}{children} // [] };
          $base = resolve($base, $objects->{$id}{projectDirPath}) if length($objects->{$id}{projectDirPath} // "");
        }
        my $place;
        $place = sub {
          my ($id, $depth) = @_;
          my ($path, $tree) = @{ $objects->{$id} }{qw(path sourceTree)};
          return $path if defined $path && $path =~ m{\A/};
          my $from = ($tree // "<group>") eq "SOURCE_ROOT" ? $base : ($tree // "<group>") ne "<group>" ? undef
            : defined $parent{$id} && $depth < 64 ? $place->($parent{$id}, $depth + 1) : $base;
          return defined $from && length($path // "") ? "$from/$path" : $from;
        };
        for my $id (sort keys %$objects) {
          my $object = $objects->{$id};
          my $dep = defined $object->{relativePath} ? resolve($base, $object->{relativePath})
            : ($object->{isa} // "") =~ /\APBXFile/ && length($object->{path} // "") ? $place->($id, 0) : undef;
          next unless defined $dep;
          1 while $dep =~ s{/(?!\.\.?/)[^/]+/\.\.(?=/|\z)}{};
          my $held = -e $dep && !foreign($dep, $top);
          $missing{path_label($dep, $app, $top)} = $dep unless $held || inside($dep);
          next unless $held;
          note($dep);
          push @queue, "$dep/Package.swift" if -f "$dep/Package.swift";
        }
      }
      my @settings = grep { /\.xcconfig\z/ } @own, @found;
      while (defined(my $settings = shift @settings)) {
        my $real = abs_path($settings) // next;
        next if $scanned{$real}++;
        my $text = slurp($real);
        while ($text =~ /^[ \t]*#include\??[ \t]*"([^"<]+)"/mg) {
          my $path = resolve(dirname($real), $1);
          named($path);
          push @settings, $path if -f $path && !foreign($path, $top);
        }
      }
      while (defined(my $manifest = shift @queue)) {
        my $real = abs_path($manifest) // next;
        next if $scanned{$real}++;
        my $dir = dirname($real);
        my $text = slurp($real);
        while ($text =~ /\.package\s*\(\s*(?:name\s*:\s*"[^"]*"\s*,\s*)?path\s*:\s*"([^"]+)"/g) {
          my $dep = resolve($dir, $1);
          next unless -d $dep && !foreign($dep, $top);
          note($dep);
          push @queue, "$dep/Package.swift" if -f "$dep/Package.swift";
        }
      }
    }
    if ($driver eq "_shell") {
      require "$lib/shell_reads.pl";
      my $is_script = sub { -f $_[0] && ($_[0] =~ /\.(?:sh|bash)\z/ || slurp($_[0]) =~ /\A#![^\n]*\b(?:ba)?sh\b/) };
      my (%trees, %texts, %listed);
      my $listed = sub {
        %listed = map { $_ => 1 } git_files($top) unless %listed;
        return $listed{ $_[0] };
      };
      my @scripts = map { abs_path($_) // () } grep { $is_script->($_) } @own;
      my %folders = map { dirname($_) => 1 } @scripts;
      my $names = join "|", map { quotemeta basename($_) } @left_out;
      my @queue;
      for my $script (@scripts) {
        my $text = slurp($script);
        my $climbs = () = $text =~ m{\.\.(?![.\w])|\bdirname\b|%/\*}g;
        my $depth = () = substr($script, length $app) =~ m{/}g;
        my $by_entry = $climbs > 1 && $text =~ /\$\{?0\b/;
        next unless $by_entry || $climbs > $depth || $text =~ /\.env\b/ || $text =~ m{(?:^|[\s"\x27=(])\.\./|--show-toplevel|^\s*(?:source|\.)\s+["\x27]?/}m
          || length $names && $text =~ /$names/;
        push @queue, map { [$script, $_] } $by_entry ? sort(keys %folders) : dirname($script);
      }
      while (my @round = grep { !$scanned{"$_->[0]\0$_->[1]"}++ } splice @queue) {
        my %wanted = map { $_->[0] => 1 } grep { !exists $trees{ $_->[0] } } @round;
        %trees = (%trees, eval { shell_trees(8, sort keys %wanted) });
        for (@round) {
          my ($file, $start) = @$_;
          my $tree = $trees{$file};
          unless ($tree) {
            $unresolved = $file;
            next;
          }
          next if $start ne dirname($file) && !shell_names($tree, "0") && hashed_already($file);
          $texts{$file} //= slurp($file);
          my ($sourced, $named, $given) = map { [grep { !foreign($_, $top) } @$_] }
            shell_reads($tree, $texts{$file}, $file, $start, $app, $top);
          named($_) for grep { m{/\.env(?:\.[^/]*)?\z} } @$sourced, @$named;
          for my $path (map { abs_path($_) // () } @$sourced) {
            next if hashed_already($path);
            note($path);
            push @queue, [$path, $start];
          }
          for my $path (map { abs_path($_) // () } @$named) {
            next if hashed_already($path) || index($path, "$top/") != 0 || !$listed->($path);
            note($path);
            push @queue, [$path, dirname($path)] if $is_script->($path);
          }
          for my $path (map { abs_path($_) // () } @$given) {
            next if inside($path) || index($path, "$top/") != 0 || index("$app/", "$path/") == 0;
            note($_) for $listed->($path) ? $path : grep { index($_, "$path/") == 0 } keys %listed;
          }
        }
      }
    }
    my $loads_env = 0;
    if ($driver eq "_typescript" || $driver eq "_svelte" || $driver eq "_javascript") {
      my $data = eval { JSON::PP->new->decode(slurp("$app/package.json")) };
      $data = {} unless ref $data eq "HASH";
      my ($scripts, @lists) = map { ref $data->{$_} eq "HASH" ? $data->{$_} : {} } qw(scripts dependencies devDependencies);
      for my $script (grep { defined && !ref } values %$scripts) {
        my @words = quotewords("[\\s;&|()]+", 0, $script);
        for my $i (0 .. $#words) {
          next unless ($words[$i] // "") =~ /(?:\A|=)--env-file(?:-if-exists)?(?:=(.+))?\z/s;
          my $path = $1 // $words[$i + 1];
          named(resolve($app, $path)) if length($path // "");
        }
      }
      $loads_env = grep { m{\A(?:vite|vitest|next|nuxt|astro|react-scripts|env-cmd|dotenv(?:-\w+)?|\@dotenvx/dotenvx)\z} } map { keys %$_ } @lists;
      $loads_env ||= grep { /\.[cm]?[jt]sx?\z/ && slurp($_) =~ /\bloadEnvFile\s*\(/ } @own;
    }
    my %env_locks = (
      _python => ["uv.lock", qr/^name = "(?:python-dotenv|python-decouple|django-environ)"$/m],
      _rust => ["Cargo.lock", qr/^name = "dotenvy?"$/m],
      _rails => ["Gemfile.lock", qr/^    dotenv \(/m],
    );
    if (my ($lock, $loader) = @{ $env_locks{$driver} // [] }) {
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
    print "\t$unresolved: unresolved at $$ ", time, "\n" if defined $unresolved;' "$1" "$GATE_LIB" \
    "$(git rev-parse --show-toplevel 2>/dev/null || pwd -P)" "$(packages_home npm "$PWD")" "${LEFT_OUT[@]+"${LEFT_OUT[@]}"}"
}

OUTSIDE_LIST="$(tmp_dir bin-lib-outside)/list"
outside_inputs() {
  local list files path
  if [ "${1:-}" = again ] && [ -f "$OUTSIDE_LIST" ]; then
    list="$(<"$OUTSIDE_LIST")"
    [[ "$list" != *": unresolved at "* ]] || return 1
    while IFS= read -r path; do
      [ -z "$path" ] || [ ! -e "$path" ] || return 1
    done <<<"$(awk -F '\t' '$1 == "" { print $3 }' "$OUTSIDE_LIST")"
  else
    list="$(outside_list "${GATE_DRIVER##*/}")" || return 1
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
  home_configs || return
  tool_inputs || return
  local -x OTHER_CHECKOUTS
  OTHER_CHECKOUTS="$(other_checkouts)" || return
  config_chains || return
  outside_inputs "${1:-}"
}

tree_hash() {
  local sum
  if command -v sha256sum >/dev/null 2>&1; then
    sum="$(tree_fingerprint "${1:-}" | sha256sum)" || return
  else
    sum="$(tree_fingerprint "${1:-}" | shasum -a 256)" || return
  fi
  printf '%s\n' "${sum%% *}"
}
