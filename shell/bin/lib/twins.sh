#!/usr/bin/env bash

# shellcheck source=app.sh
. "${BASH_SOURCE[0]%/*}/app.sh"

SHORT=0
MEASURED=0
SEEN=$'\n'
SOURCES=()
TWINS=()

needs_twin() { return 0; }
needs_source() { return 0; }
is_stray_test() { return 1; }
holds_test() { return 0; }

short() {
  echo "bin/test: $*" >&2
  SHORT=1
}

has_test_call() { grep -qE "$2" "$1"; }

add_source() {
  [[ "$SEEN" != *$'\n'"$1"$'\n'* ]] || return 0
  SEEN+="$1"$'\n'
  SOURCES+=("$1")
}

add_twin() {
  [[ "$SEEN" != *$'\n'"$1"$'\n'* ]] || return 0
  SEEN+="$1"$'\n'
  TWINS+=("$1")
  holds_test "$1" || short "$1 holds no test"
}

pair_file() {
  local path="$1" other
  if is_source "$path"; then
    add_source "$path"
    other="$(test_for_source "$path")"
    if [ -f "$other" ]; then
      add_twin "$other"
    elif needs_twin "$path"; then
      short "no mirrored test for $path → $other"
    fi
  elif is_test "$path"; then
    add_twin "$path"
    other="$(source_for_test "$path")"
    if [ -f "$other" ] && is_source "$other"; then
      add_source "$other"
    elif needs_source "$path" "$other"; then
      short "no source for test $path${other:+ → $other}"
    fi
  elif is_stray_test "$path"; then
    stray "$path"
  fi
}

pair_files() {
  local path
  read_paths "$@"
  pick_files true
  for path in ${FILES[@]+"${FILES[@]}"}; do
    pair_file "$path"
  done
  if ! checks_settings && [ "$SHORT${#SOURCES[@]}${#TWINS[@]}" = 000 ]; then
    echo "bin/test: found no source or test in ${NAMED[*]}" >&2
    exit 1
  fi
}

hold_row() {
  local lines branches
  read -r lines _ branches _ <<<"$2"
  if [ "${lines%/*}" != "${lines#*/}" ] || [ "${branches%/*}" != "${branches#*/}" ]; then
    short "$1 at $2 (need 100/100)"
  fi
}

hold_rows() {
  local rows row at=0
  [ "${#SOURCES[@]}" -gt 0 ] || return 0
  rows="$(file_covs "${SOURCES[@]}")" || exit 1
  while IFS= read -r row; do
    if [ "$row" = missing ]; then
      short "${SOURCES[$at]} has no coverage row (need 100%)"
    else
      MEASURED=$((MEASURED + 1))
      hold_row "${SOURCES[$at]}" "$row"
    fi
    at=$((at + 1))
  done <<<"$rows"
}

end_run() {
  [ "$ALL_FILES" -eq 0 ] || [ "${#SOURCES[@]}" -gt 0 ] || short "found no source to hold at 100%"
  [ "$SHORT$1" = 00 ] || exit 1
  echo "bin/test: coverage bar held on $MEASURED source(s)"
}
