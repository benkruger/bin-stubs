#!/usr/bin/env bash

prettier_reads() {
  [[ "$1" != *.md ]]
}

prettier_files() {
  local mode=--write
  list_files prettier_reads "$@"
  only_authored
  [ "${#FILES[@]}" -gt 0 ] || return 0
  ! check_only || mode=--check
  "$(node_bin prettier)" "$mode" --ignore-unknown --log-level=warn "${FILES[@]}"
}
