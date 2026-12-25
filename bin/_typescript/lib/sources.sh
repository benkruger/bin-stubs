#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"

# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

SCRIPT_EXTS=(ts tsx mts cts js jsx mjs cjs)

lang_changed_files() {
  changed_files node_modules .venv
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
    tests/*.test.[jt]s | tests/*.test.[cm][jt]s | tests/*.test.[jt]sx) return 0 ;;
    *) return 1 ;;
  esac
}

is_stray_test() {
  case "$1" in
    e2e/* | node_modules/* | */node_modules/*) return 1 ;;
    *.test.[jt]s | *.test.[cm][jt]s | *.test.[jt]sx | *.spec.[jt]s | *.spec.[cm][jt]s | *.spec.[jt]sx) ;;
    *) return 1 ;;
  esac
  ! is_test "$1"
}

is_source() {
  ! is_node_setting "$1" || return 1
  ! linked_source "$1" || return 1
  case "$1" in
    tests/* | e2e/* | node_modules/* | dist/* | public/* | coverage/* | */node_modules/*) return 1 ;;
    *.d.ts | *.d.mts | *.d.cts) return 1 ;;
    *.test.[jt]s | *.test.[cm][jt]s | *.test.[jt]sx) return 1 ;;
    *.spec.[jt]s | *.spec.[cm][jt]s | *.spec.[jt]sx) return 1 ;;
    *.[jt]s | *.[cm][jt]s | *.[jt]sx) return 0 ;;
    *) return 1 ;;
  esac
}

test_for_source() {
  local rel="${1#src/}" ext
  rel="${rel%.*}"
  for ext in "${1##*.}" "${SCRIPT_EXTS[@]}"; do
    if [ -f "tests/${rel}.test.${ext}" ]; then
      echo "tests/${rel}.test.${ext}"
      return
    fi
  done
  echo "tests/${rel}.test.${1##*.}"
}

source_for_test() {
  local rel="${1#tests/}" base ext
  rel="${rel%.test.*}"
  for base in "src/${rel}" "${rel}"; do
    for ext in "${1##*.}" "${SCRIPT_EXTS[@]}"; do
      if [ -f "${base}.${ext}" ] && is_source "${base}.${ext}"; then
        echo "${base}.${ext}"
        return
      fi
    done
  done
  echo "src/${rel}.ts"
}

sources_of_twin() {
  local rel="${1#tests/}" base ext
  rel="${rel%.test.*}"
  for base in "src/${rel}" "${rel}"; do
    for ext in "${SCRIPT_EXTS[@]}"; do
      if [ -f "${base}.${ext}" ] && is_source "${base}.${ext}" && [ "$(test_for_source "${base}.${ext}")" = "$1" ] &&
        ! { [ "${root_app:-0}" -eq 1 ] && is_app_dir "$PWD/${base%%/*}"; }; then
        echo "${base}.${ext}"
      fi
    done
  done
}
