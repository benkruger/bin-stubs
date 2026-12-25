#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"

# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

SCRIPT_EXTS=(js ts mjs cjs mts cts jsx tsx)

lang_changed_files() {
  changed_files node_modules .venv dist
}

APP_AT_ROOT=0
if [ "$(pwd -P)" = "$(git rev-parse --show-toplevel 2>/dev/null)" ]; then
  APP_AT_ROOT=1
fi

in_nested_app() {
  local top="${1%%/*}"
  [ "$APP_AT_ROOT" -eq 1 ] && [ "$top" != "$1" ] && is_app_dir "$PWD/$top"
}

is_test() {
  case "$1" in
    e2e/* | node_modules/* | */node_modules/*) return 1 ;;
    *.test.[jt]s | *.test.[cm][jt]s | *.test.[jt]sx) return 0 ;;
    *.spec.[jt]s | *.spec.[cm][jt]s | *.spec.[jt]sx) return 0 ;;
    *) return 1 ;;
  esac
}

is_stray_test() {
  return 1
}

is_source() {
  ! is_node_setting "$1" || return 1
  ! linked_source "$1" || return 1
  case "$1" in
    tests/* | e2e/* | node_modules/* | dist/* | public/* | coverage/* | */node_modules/*) return 1 ;;
    *.d.ts | *.d.mts | *.d.cts) return 1 ;;
  esac
  ! is_test "$1" || return 1
  case "$1" in
    *.svelte | *.[jt]s | *.[cm][jt]s | *.[jt]sx) return 0 ;;
    *) return 1 ;;
  esac
}

twin_names() {
  local dir="" stem="${1##*/}" own="${1##*.}" strip ext name names
  [ "$stem" = "$1" ] || dir="${1%/*}/"
  names=("${stem%.*}")
  [ "$own" != svelte ] || names=("$stem" "${stem%.*}")
  strip="${dir#src/}"
  for name in "${names[@]}"; do
    for ext in "$own" "${SCRIPT_EXTS[@]}"; do
      [ "$ext" != svelte ] || continue
      printf '%s\n' "tests/$strip$name.test.$ext" "tests/$strip$name.spec.$ext" \
        "$dir$name.test.$ext" "$dir$name.spec.$ext"
    done
  done
}

test_for_source() {
  local name strip="${1#src/}" ext=js
  while IFS= read -r name; do
    if [ -f "$name" ]; then
      printf '%s\n' "$name"
      return
    fi
  done < <(twin_names "$1")
  case "$1" in
    *.ts | *.mts | *.cts | *.tsx) ext=ts ;;
    *.svelte) [ ! -f tsconfig.json ] || ext=ts ;;
  esac
  printf '%s\n' "tests/${strip%.*}.test.$ext"
}

source_candidates() {
  local dir="" stem="${1##*/}" base ext
  [ "$stem" = "$1" ] || dir="${1%/*}/"
  stem="${stem%.*}"
  stem="${stem%.test}"
  stem="${stem%.spec}"
  case "$dir" in
    tests/*) set -- "src/${dir#tests/}" "${dir#tests/}" "$dir" ;;
    *) set -- "$dir" ;;
  esac
  for base in "$@"; do
    case "$stem" in
      *.svelte) printf '%s\n' "$base$stem" ;;
    esac
    for ext in svelte "${SCRIPT_EXTS[@]}"; do
      printf '%s\n' "$base$stem.$ext"
    done
  done
}

source_for_test() {
  local name twin first="" lacking="" paired=""
  while IFS= read -r name; do
    [ -n "$first" ] || first="$name"
    if [ -f "$name" ] && is_source "$name" && grep -qxF -- "$1" <<<"$(twin_names "$name")"; then
      twin="$(test_for_source "$name")"
      if [ "$twin" = "$1" ] && [ -f "$twin" ]; then
        printf '%s\n' "$name"
        return
      fi
      [ -f "$twin" ] || lacking="${lacking:-$name}"
      paired="${paired:-$name}"
    fi
  done < <(source_candidates "$1")
  printf '%s\n' "${lacking:-${paired:-$first}}"
}

sources_of_twin() {
  local name
  while IFS= read -r name; do
    if [ -f "$name" ] && is_source "$name" && [ "$(test_for_source "$name")" = "$1" ] &&
      ! { [ "${root_app:-0}" -eq 1 ] && is_app_dir "$PWD/${name%%/*}"; }; then
      printf '%s\n' "$name"
    fi
  done < <(source_candidates "$1" | awk '!seen[$0]++')
}
