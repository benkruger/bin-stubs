#!/usr/bin/env bash

# shellcheck source=../../lib/files.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/files.sh"

app_file() {
  local path="$1" links="${2:-}"
  [ -f "$path" ] || return 1
  [ -n "$links" ] || [ ! -L "$path" ] || return 1
  ! in_sibling_app "$path"
}

app_files() {
  local path links="" listed
  if [ "${1:-}" = --links ]; then
    links=1
    shift
  fi
  APP_FILES=()
  listed="$(tmp_file bin-ios-files)"
  git ls-files -z --cached --others --exclude-standard -- "$@" >"$listed" || return 1
  while IFS= read -r -d '' path; do
    app_file "$path" "$links" || continue
    APP_FILES+=("$path")
  done <"$listed"
}

swift_files() {
  local path listing
  SWIFT_FILES=()
  read_paths "$@"
  if [ "$ALL_FILES" -eq 1 ]; then
    app_files '*.swift'
    SWIFT_FILES=(${APP_FILES[@]+"${APP_FILES[@]}"})
    return 0
  fi
  if [ "${#NAMED[@]}" -eq 0 ]; then
    listing="$(changed_files .build)" || return 1
  else
    listing="$(named_files "${NAMED[@]}")" || return 1
  fi
  while IFS= read -r path; do
    path="${path#./}"
    case "$path" in
      *.swift) ! app_file "$path" || SWIFT_FILES+=("$path") ;;
    esac
  done <<<"$listing"
}
