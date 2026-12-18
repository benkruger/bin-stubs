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

is_source() {
  case "$1" in
    tests/* | .venv/* | conftest.py) return 1 ;;
    *.py) ;;
    *) return 1 ;;
  esac
  [ ! -d src ] || [ "${1#src/}" != "$1" ]
}

python_script() {
  local first=""
  case "$1" in
    *.py | *.pyi | *.ipynb) return 1 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" == '#!'*python* ]] && LC_ALL=C grep -Iq . "$1"
}

needs_twin() {
  [ "$(basename "$1")" != "__init__.py" ]
}

is_test() {
  case "$1" in
    tests/*) ;;
    *) return 1 ;;
  esac
  case "${1##*/}" in
    test_*.py | *_test.py) return 0 ;;
    *) return 1 ;;
  esac
}

is_stray_test() {
  is_source "$1" && return 1
  is_test "$1" && return 1
  case "${1##*/}" in
    test_*.py | *_test.py) return 0 ;;
    *) return 1 ;;
  esac
}

test_for_source() {
  local rel="$1" dir base
  if [[ "$rel" == src/* ]]; then
    rel="${rel#src/}"
  fi
  dir="tests/$(dirname "$rel")"
  dir="${dir%/.}"
  base="$(basename "$rel" .py)"
  if [ ! -f "$dir/test_${base}.py" ] && [ -f "$dir/${base}_test.py" ]; then
    echo "$dir/${base}_test.py"
  else
    echo "$dir/test_${base}.py"
  fi
}

source_for_test() {
  local rel="${1#tests/}" dir base
  base="$(basename "$rel")"
  case "$base" in
    test_*) base="${base#test_}" ;;
    *_test.py) base="${base%_test.py}.py" ;;
  esac
  dir="$(dirname "$rel")"
  if [ "$dir" = "." ]; then
    if [ -f "src/${base}" ]; then
      echo "src/${base}"
    else
      echo "${base}"
    fi
  else
    if [ -f "src/${dir}/${base}" ]; then
      echo "src/${dir}/${base}"
    else
      echo "${dir}/${base}"
    fi
  fi
}
