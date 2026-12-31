#!/usr/bin/env bash

# shellcheck source=app.sh
. "${BASH_SOURCE[0]%/*}/app.sh"

SHORT=0
SEEN=$'\n'
TWINS=()

short() {
  echo "bin/test: $*" >&2
  SHORT=1
}

add_twin() {
  [[ "$SEEN" != *$'\n'"$1"$'\n'* ]] || return 0
  SEEN+="$1"$'\n'
  TWINS+=("$1")
}

pair_file() {
  local path="$1" other
  if is_source "$path"; then
    other="$(test_for_source "$path")"
    if [ -f "$other" ]; then
      add_twin "$other"
    else
      short "no mirrored test for $path → $other"
    fi
  elif is_test "$path"; then
    add_twin "$path"
    other="$(source_for_test "$path")"
    [ -f "$other" ] || short "no source for test $path → $other"
  fi
}

pair_files() {
  local path
  read_paths "$@"
  pick_files true
  for path in ${FILES[@]+"${FILES[@]}"}; do
    pair_file "$path"
  done
  if ! checks_settings && [ "$SHORT${#TWINS[@]}" = 00 ]; then
    echo "bin/test: found no source or test in ${NAMED[*]}" >&2
    exit 1
  fi
}
