#!/usr/bin/env bash

GATE_LIB="${BASH_SOURCE[0]%/*}"
GATE_FROM="${GATE_FROM:-${BASH_SOURCE[1]}}"
GATE_DRIVER="${GATE_FROM%/*}"
# shellcheck source=apps.sh
. "${GATE_LIB:-/}/apps.sh"
# shellcheck source=tmp.sh
. "${GATE_LIB:-/}/tmp.sh"
GATE_LIB="$(cd "${GATE_LIB:-/}" && pwd)"
GATE_DRIVER="$(cd "${GATE_DRIVER:-/}" && pwd)"

PINS=(package-lock.json uv.lock Cargo.lock .nvmrc .python-version .ruby-version rust-toolchain.toml rust-toolchain .xcode-version)

hash_files() {
  local base="$1" f files=()
  shift
  while IFS= read -r -d '' f; do
    [ -f "$base/$f" ] && files+=("$f")
  done < <(git -C "$base" ls-files -z --cached --others --exclude-standard -- "$@" ':(top,exclude,glob)**/.ci-timeout' |
    LC_ALL=C sort -zu)
  [ "${#files[@]}" -gt 0 ] || return 0
  paste -d ' ' <(printf '%s\n' "${files[@]}") <(cd "$base" && git hash-object -- "${files[@]}")
}

gate_fingerprint() {
  local base="${GATE_LIB%/*}" driver
  driver="${GATE_DRIVER#"$base"}"
  driver="${driver#/}"
  hash_files "$base" "${GATE_LIB#"$base"/}" "${driver:-.}"
}

listed_inputs() {
  local path paths=()
  [ -f .ci-inputs ] || return 0
  while IFS= read -r path || [ -n "$path" ]; do
    if [ ! -e "$path" ]; then
      echo "bin/ci: .ci-inputs lists $path, which does not exist" >&2
      return 1
    fi
    paths+=("$path")
  done <.ci-inputs
  [ "${#paths[@]}" -eq 0 ] || hash_files . "${paths[@]}"
}

pins_above() {
  local dir top name
  dir="$(pwd -P)"
  top="$(git rev-parse --show-toplevel)"
  while [ "$dir" != "$top" ]; do
    dir="${dir%/*}"
    for name in "${PINS[@]}"; do
      [ ! -f "$dir/$name" ] || printf 'above %s %s\n' "${dir#"$top"}/$name" "$(git hash-object --no-filters -- "$dir/$name")"
    done
  done
}

content_tree() {
  local dir real prefix
  dir="$(tmp_dir bin-lib-tree-sentinel)"
  real="$(git rev-parse --path-format=absolute --git-path index)" || return
  cp "$real" "$dir/index" || return
  prefix="$(git rev-parse --show-prefix)" || return
  GIT_INDEX_FILE="$dir/index" git add -u &&
    git ls-files -z --others --exclude-standard -- . "${@/#/:(exclude,literal)}" |
    GIT_INDEX_FILE="$dir/index" git update-index --add -z --stdin &&
    GIT_INDEX_FILE="$dir/index" git rm -r -q --cached --ignore-unmatch -- ':(glob)**/.ci-timeout' "$@" &&
    GIT_INDEX_FILE="$dir/index" git write-tree ${prefix:+"--prefix=$prefix"}
}

leave_out() {
  local path
  LEFT_OUT=(CLAUDE.md README.md)
  while IFS= read -r path; do
    LEFT_OUT+=("$path")
  done < <(sibling_apps)
  while IFS= read -r -d '' path; do
    LEFT_OUT+=("$path")
  done < <(git ls-files -z --cached --others --exclude-standard -- ':(glob).claude/**/*.md' ':(glob)checks/**/*.md')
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
  printf 'toolchain %s\n' "${TOOLCHAIN_VERSION:-}"
  pins_above || return
  listed_inputs
}

tree_hash() {
  local sum
  sum="$(tree_fingerprint | shasum -a 256)" || return
  printf '%s\n' "${sum%% *}"
}
