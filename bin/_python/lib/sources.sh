#!/usr/bin/env bash

# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

django_migration() {
  [[ "/$1" == */migrations/*.py ]] && grep -qs '^class Migration(migrations\.Migration):' "$1"
}

is_source() {
  case "$1" in
    tests/* | conftest.py) return 1 ;;
    *.py) ;;
    *) return 1 ;;
  esac
  ! django_migration "$1" || return 1
  [ ! -d src ] || [ "${1#src/}" != "$1" ]
}

python_script() {
  local first=""
  IFS= read -r first <"$1" || true
  [[ "$first" == '#!'*python* ]]
}

python_file() {
  [[ "$1" == *.py || "$1" == *.ipynb ]] || python_script "$1"
}

needs_twin() {
  [ "$(basename "$1")" != "__init__.py" ]
}

test_name() {
  [[ "${1##*/}" == test_*.py || "${1##*/}" == *_test.py ]]
}

is_test() {
  [[ "$1" == tests/* ]] && test_name "$1"
}

is_stray_test() {
  test_name "$1" && ! is_source "$1" && ! is_test "$1"
}

test_for_source() {
  local rel="${1#src/}" dir base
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
  local rel="${1#tests/}" base
  base="$(basename "$rel")"
  case "$base" in
    test_*) base="${base#test_}" ;;
    *_test.py) base="${base%_test.py}.py" ;;
  esac
  rel="$(dirname "$rel")/$base"
  rel="${rel#./}"
  if [ -f "src/$rel" ]; then
    echo "src/$rel"
  else
    echo "$rel"
  fi
}
