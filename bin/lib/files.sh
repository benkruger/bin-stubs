#!/usr/bin/env bash

# shellcheck source=../lib/deletions.sh
. "${BASH_SOURCE[0]%/*}/deletions.sh"
# shellcheck source=../lib/gated.sh
. "${BASH_SOURCE[0]%/*}/gated.sh"

read_paths() {
  local script="${0##*/}" arg
  ALL_FILES=0
  CHECK_ONLY=0
  NAMED=()
  for arg in "$@"; do
    case "$arg" in
      --all) ALL_FILES=1 ;;
      -*)
        if [ "$script $arg" != "format --check" ]; then
          echo "bin/$script: unknown argument: $arg" >&2
          exit 2
        fi
        CHECK_ONLY=1
        ;;
      *) NAMED+=("$arg") ;;
    esac
  done
}

check_only() {
  [ "$CHECK_ONLY" -eq 1 ]
}

app_listing() {
  if [ "$ALL_FILES" -eq 1 ]; then
    git ls-files -z --cached --others --exclude-standard -- . | tr '\0' '\n'
  elif [ "${#NAMED[@]}" -gt 0 ]; then
    named_files "${NAMED[@]}"
  else
    lang_changed_files
  fi
}

pick_files() {
  local wanted="$1" listing path
  FILES=()
  listing="$(app_listing)"
  while IFS= read -r path; do
    [ -f "$path" ] || continue
    "$wanted" "$path" || continue
    ! in_sibling_app "$path" || continue
    FILES+=("$path")
  done <<<"$listing"
}

list_files() {
  local wanted="$1"
  shift
  read_paths "$@"
  pick_files "$wanted"
}

only_authored() {
  local listing path
  listing="$(authored_files ${FILES[@]+"${FILES[@]}"})"
  FILES=()
  while IFS= read -r path; do
    [ -z "$path" ] || FILES+=("$path")
  done <<<"$listing"
}
