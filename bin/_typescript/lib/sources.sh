#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"

# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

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
    tests/*.test.ts | tests/*.test.tsx | tests/*.test.mts | tests/*.test.cts) return 0 ;;
    *) return 1 ;;
  esac
}

is_stray_test() {
  case "$1" in
    e2e/* | node_modules/* | */node_modules/*) return 1 ;;
    *.test.ts | *.test.tsx | *.test.mts | *.test.cts | *.spec.ts | *.spec.tsx | *.spec.mts | *.spec.cts) ;;
    *) return 1 ;;
  esac
  ! is_test "$1"
}

is_source() {
  case "$1" in
    */*) ;;
    *) return 1 ;;
  esac
  case "$1" in
    tests/* | e2e/* | node_modules/* | dist/* | public/* | coverage/* | */node_modules/*) return 1 ;;
    *.d.ts | *.d.mts | *.d.cts) return 1 ;;
    *.test.ts | *.test.tsx | *.test.mts | *.test.cts) return 1 ;;
    *.spec.ts | *.spec.tsx | *.spec.mts | *.spec.cts) return 1 ;;
    *.ts | *.tsx | *.mts | *.cts) return 0 ;;
    *) return 1 ;;
  esac
}

test_for_source() {
  local rel="${1#src/}" ext
  rel="${rel%.*}"
  for ext in "${1##*.}" ts tsx mts cts; do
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
    for ext in "${1##*.}" tsx mts cts ts; do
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
    for ext in tsx mts cts ts; do
      if [ -f "${base}.${ext}" ] && is_source "${base}.${ext}" && [ "$(test_for_source "${base}.${ext}")" = "$1" ] &&
        ! { [ "${root_app:-0}" -eq 1 ] && is_app_dir "$PWD/${base%%/*}"; }; then
        echo "${base}.${ext}"
      fi
    done
  done
}
