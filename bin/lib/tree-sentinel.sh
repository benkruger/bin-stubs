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
  _shell) ANCESTOR_NAMES=(.shellcheckrc shellcheckrc) ;;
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
  local d excludes=()
  for d in ./*/; do
    [ -d "$d" ] || continue
    if is_app_dir "$d"; then
      d="${d%/}"
      excludes+=("${d#./}")
    fi
  done
  content_tree "${excludes[@]+"${excludes[@]}"}" CLAUDE.md README.md .claude checks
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

tree_fingerprint() {
  if [ "${ROOT_APP:-0}" = 1 ]; then
    root_app_fingerprint || return
  else
    content_tree || return
    [ -z "$GATE_PRINT" ] || printf '%s\n' "$GATE_PRINT"
  fi
  ancestor_configs || return
  config_chains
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
