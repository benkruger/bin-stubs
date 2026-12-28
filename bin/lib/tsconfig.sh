#!/usr/bin/env bash

STRICT_FLAGS='["alwaysStrict", "noImplicitAny", "noImplicitThis", "strictBindCallApply", "strictBuiltinIteratorReturn", "strictFunctionTypes", "strictNullChecks", "strictPropertyInitialization", "useUnknownInCatchVariables"]'

type_lookup_dir() {
  local at="$1" dir levels=()
  dir="$(pwd -P)"
  while [ -n "$dir" ]; do
    levels=("$dir" ${levels[@]+"${levels[@]}"})
    dir="${dir%/*}"
  done
  for dir in "${levels[@]}"; do
    at="$at/up"
    mkdir "$at"
    [ ! -d "$dir/node_modules" ] || ln -s "$dir/node_modules" "$at/node_modules"
  done
  printf '%s\n' "$at"
}

tsconfig_loose() {
  local version="" loose
  jq -e '.compilerOptions | has("strict")' "$1" >/dev/null || version="$("$2" --version)"
  loose="$(jq -r --argjson flags "$STRICT_FLAGS" --arg version "$version" '.compilerOptions as $o
    | (if $o.strict == true or ($version | test("Version ([6-9]|[1-9][0-9])[.]")) then empty else "strict is not true" end),
      ($flags[] | select($o[.] == false) | "\(.) is false")
    | "bin/build: tsconfig turns type checking down: \(.)"' "$1")" || return 1
  [ -z "$loose" ] || {
    printf '%s\n' "$loose" >&2
    return 1
  }
}

skipped_declarations() {
  local config="$1" path rc=0
  shift
  jq -e '.compilerOptions.skipLibCheck == true' "$config" >/dev/null || return 0
  for path in "$@"; do
    if [[ "$path" =~ \.d\.ts$ ]]; then
      echo "bin/build: skipLibCheck skips the app's own $path" >&2
      rc=1
    fi
  done
  return "$rc"
}
