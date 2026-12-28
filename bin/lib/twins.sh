#!/usr/bin/env bash

# shellcheck source=../lib/files.sh
. "${BASH_SOURCE[0]%/*}/files.sh"

UNMEASURED=0

needs_source() { return 0; }
holds_test() { return 0; }
kept() { is_source "$2" || is_test "$2" || is_stray_test "$2"; }

has_test_call() {
  grep -qE "$2" "$1" || {
    echo "bin/test: $1 holds no test" >&2
    return 1
  }
}

read_words() {
  local lang="$1" arg path before
  shift
  SETTINGS=0
  if [ "${1:-}" = --settings ]; then
    SETTINGS=1
    shift
  fi
  split_arguments "$lang" "$@"
  ALL_FILES="$(split_all)"
  OPTIONS=(${SPLIT_OPTIONS[@]+"${SPLIT_OPTIONS[@]}"})
  PATHS=()
  for arg in ${SPLIT_WORDS[@]+"${SPLIT_WORDS[@]}"}; do
    if [ -d "$arg" ]; then
      before="${#PATHS[@]}"
      while IFS= read -r path; do
        if [ -f "$path" ] && kept "$arg" "$path"; then
          PATHS+=("$path")
        fi
      done < <(named_files "$arg")
      if [ "${#PATHS[@]}" -eq "$before" ]; then
        echo "bin/test: $arg holds no source or test" >&2
        exit 1
      fi
    elif [ -e "$(selected_path "$arg")" ]; then
      PATHS+=("$arg")
    else
      OPTIONS+=("$arg")
    fi
  done
}

all_files() {
  [ "$ALL_FILES" -eq 1 ]
}

checks_settings() {
  all_files || [ "$SETTINGS" -eq 1 ]
}

only_settings() {
  [ "$SETTINGS" -eq 1 ] && [ "${#PATHS[@]}" -eq 0 ]
}

twin_or_exit() {
  TWIN="$(test_for_source "$1")"
  if [ ! -f "$TWIN" ]; then
    echo "bin/test: no mirrored test for $1 → $TWIN" >&2
    exit 1
  fi
}

name_targets() {
  local arg path
  TARGETS=()
  for arg in ${PATHS[@]+"${PATHS[@]}"}; do
    path="$(selected_path "$arg")"
    if ! kept "$path" "$path"; then
      echo "bin/test: $path is neither a source nor a test" >&2
      exit 1
    fi
    if is_source "$path"; then
      needs_twin "$path" || continue
      twin_or_exit "$path"
      arg="$TWIN"
    fi
    TARGETS+=("$arg")
  done
}

add_source() {
  among "$1" ${REQUIRED[@]+"${REQUIRED[@]}"} || REQUIRED+=("$1")
}

add_twin() {
  among "$1" ${TWINS[@]+"${TWINS[@]}"} || TWINS+=("$1")
}

collect_path() {
  local path="$1" twin src
  if is_source "$path"; then
    add_source "$path"
    twin="$(test_for_source "$path")"
    if [ -f "$twin" ]; then
      add_twin "$twin"
    elif needs_twin "$path"; then
      MISSING+=("$path → $twin")
    fi
  elif is_test "$path"; then
    add_twin "$path"
    src="$(source_for_test "$path")"
    if [ -f "$src" ] && is_source "$src"; then
      add_source "$src"
    elif needs_source "$path" "$src"; then
      ORPHANS+=("$path${src:+ → $src}")
    fi
  elif is_stray_test "$path"; then
    STRAYS+=("$path")
  fi
}

collect_twins() {
  local path listing
  NAMED=()
  REQUIRED=()
  TWINS=()
  MISSING=()
  ORPHANS=()
  STRAYS=()
  if [ "${#PATHS[@]}" -gt 0 ]; then
    for path in "${PATHS[@]}"; do
      collect_path "$(selected_path "$path")"
    done
    return 0
  fi
  listing="$(app_listing)"
  while IFS= read -r path; do
    [ -f "$path" ] || continue
    ! in_sibling_app "$path" || continue
    collect_path "$path"
  done <<<"$listing"
}

report_twins() {
  local path short=0
  for path in ${MISSING[@]+"${MISSING[@]}"}; do
    echo "bin/test: no mirrored test for $path" >&2
    short=1
  done
  for path in ${ORPHANS[@]+"${ORPHANS[@]}"}; do
    echo "bin/test: no source for test $path" >&2
    short=1
  done
  for path in ${STRAYS[@]+"${STRAYS[@]}"}; do
    stray "$path"
    short=1
  done
  for path in ${TWINS[@]+"${TWINS[@]}"}; do
    holds_test "$path" || short=1
  done
  return "$short"
}

hold_row() {
  local lines branches
  if [ "$2" = missing ]; then
    echo "bin/test: $1 has no coverage row (need 100/100)" >&2
    return 1
  fi
  read -r lines _ branches _ <<<"$2"
  if [ "${lines%/*}" != "${lines#*/}" ] || [ "${branches%/*}" != "${branches#*/}" ]; then
    echo "bin/test: $1 at $2 (need 100/100)" >&2
    return 1
  fi
}

end_run() {
  if all_files && [ "${#REQUIRED[@]}" -eq 0 ]; then
    echo "bin/test: --all found no source to hold at 100%" >&2
    exit 1
  fi
  [ "$1" -eq 0 ] || exit 1
  [ "$2" -eq 0 ] || exit "$2"
  echo "bin/test: coverage bar held on $((${#REQUIRED[@]} - UNMEASURED)) source(s)"
}

hold_rows() {
  local rows row i=0 short=0
  [ "${#REQUIRED[@]}" -gt 0 ] || return 0
  rows="$(file_covs "${REQUIRED[@]}")" || return 1
  while IFS= read -r row; do
    hold_row "${REQUIRED[$i]}" "$row" || short=1
    i=$((i + 1))
  done <<<"$rows"
  return "$short"
}
