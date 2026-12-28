#!/usr/bin/env bash

# shellcheck source=scripts.sh
. "$(dirname "${BASH_SOURCE[0]}")/scripts.sh"

vendored() {
  at_repo_root || return 1
  [ -n "${VENDORED+x}" ] || VENDORED="$(
    list_files shell_script --all
    marked_files linguist-vendored "${FILES[@]}"
  )"
  [[ $'\n'"$VENDORED"$'\n' == *$'\n'"$1"$'\n'* ]]
}

is_source() {
  [[ "$1" != test/* ]] || return 1
  [ ! -e "$1" ] || { shell_script "$1" && ! in_sibling_app "$1" && ! vendored "$1"; }
}

is_test() {
  [[ "$1" == test/*_test.sh ]]
}

test_for_source() {
  local base="${1%.sh}"
  base="${base%.bash}"
  printf 'test/%s_test.sh\n' "$base"
}

source_for_test() {
  local base="${1#test/}" candidate
  base="${base%_test.sh}"
  for candidate in "$base" "$base.sh" "$base.bash"; do
    if [ -f "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  printf '%s\n' "$base"
}
