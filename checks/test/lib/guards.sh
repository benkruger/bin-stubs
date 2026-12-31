#!/usr/bin/env bash

export COMMENT_FOUND="a comment"
export SKIP_FOUND="a test that does not run"

found_lines() {
  sed -nE "s#^guards: ($1:[0-9]+): $2.*#\1#p" "${LAST_LOG}" | sort -u -t: -k1,1 -k2,2n | sed "s#^$1:##" | tr '\n' ' ' |
    sed 's/ $//'
}

assert_found() {
  assert_eq "$(found_lines "$1" "$2")" "$3" "the lines of $1 reported as: $2"
}

forms_repo() {
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^checks/bin/(guards$|lib/)'
}

unignored() {
  run_log "$1/checks/bin/guards"
  sed -n 's/^guards: \.gitignore does not ignore \([^ ]*\).*/\1/p' "${LAST_LOG}" | tr '\n' ' '
}

notebook() {
  jq -n '{cells: [{cell_type: "code", execution_count: null, metadata: {}, outputs: [],
    source: ["import os\n", "x=1\n"]}], metadata: {language_info: {name: "python"}}, nbformat: 4,
    nbformat_minor: 5}' >"$1/notes.ipynb"
}

plant() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "${@:2}" >"$1"
}

finds() {
  local tool="$1" file="$2" want="$3"
  assert_eq "$(perl "$BIN_STUBS/checks/bin/lib/$tool.pl" "$file" | sed "s|^$file:||" | tr '\n' ' ')" "$want" "what $tool.pl finds in ${file##*/}"
}
