#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"

# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

lang_changed_files() {
  changed_files node_modules .venv
}

django_migration() {
  [[ "/$1" == */migrations/*.py ]] && grep -qs '^class Migration(migrations\.Migration):' "$1"
}

is_source() {
  case "$1" in
    tests/* | .venv/* | conftest.py) return 1 ;;
    *.py) ;;
    *) return 1 ;;
  esac
  ! django_migration "$1" || return 1
  [ ! -d src ] || [ "${1#src/}" != "$1" ]
}

name_missing_inits() {
  local top=. twice lost path
  twice="$(perl -ne 'if (/import file mismatch/) { print " . " } elsif (/Duplicate module named|Source file found twice/) { print " $1 " while /"(?:\w+\.)*(\w+)"/g }' "$1")"
  lost="$(perl -ne 'print " $1 " while /Cannot find implementation or library stub for module named "(\w+)/g' "$1")"
  [ -n "$twice$lost" ] || return 0
  [ ! -d src ] || top=src
  git ls-files --cached --others --exclude-standard -- '*.py' | while IFS= read -r path; do
    [ ! -f "$path" ] || printf '%s\n' "$path"
  done | awk -v top="$top" -v twice="$twice" -v lost="$lost" '
    function need(dir, stop) {
      do { needed[dir] } while (dir != stop && sub(/\/[^\/]*$/, "", dir))
    }
    {
      base = dir = $0
      sub(/.*\//, "", base)
      if (!sub(/\/[^\/]*$/, "", dir)) dir = "."
      if (base == "__init__.py") { held[dir]; next }
      if (dir ~ /[^A-Za-z0-9_\/]/) next
      stop = $0 ~ /^tests\// ? "tests" : top
      if (stop != "." && index($0, stop "/") != 1) next
      stem = package = base
      sub(/\.py$/, "", stem)
      if (dir != stop) package = stop == "." ? dir : substr(dir, length(stop) + 2)
      sub(/\/.*/, "", package)
      if (index(twice, " " stem " ") || (stop == top && index(lost, " " package " "))) need(dir, stop)
      same[stop, base]++
      dirs[stop, base] = dirs[stop, base] dir "\n"
    }
    END {
      for (key in same) {
        if (same[key] < 2 || twice == "") continue
        split(key, part, SUBSEP)
        n = split(dirs[key], shared, "\n")
        for (i = 1; i < n; i++) { need(shared[i], part[1]) }
      }
      delete needed[top]
      for (dir in needed) {
        if (!(dir in held)) print dir "/__init__.py is missing; add it, empty, so Python can tell the modules in this folder apart"
      }
    }' | LC_ALL=C sort | sed "s|^|${0##*/}: |; s|^|bin/|" >&2
}

python_script() {
  local first=""
  IFS= read -r first <"$1" || true
  [[ "$first" == '#!'*python* ]] && LC_ALL=C grep -Iq . "$1"
}

python_file() {
  [[ "$1" == *.py || "$1" == *.pyi || "$1" == *.ipynb ]] || python_script "$1"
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
