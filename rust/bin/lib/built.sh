#!/usr/bin/env bash

built_check() {
  local folder="$1" path had=""
  shift
  BUILT_STAMP="$folder/.bin-stubs-built"
  BUILT_HASH="$(
    printf '%s\n' "${TOOLCHAIN_VERSION:-}"
    for path in "$@"; do
      [ ! -f "$path" ] || printf '%s %s\n' "$path" "$(git hash-object --no-filters -- "$path")"
    done
  )"
  BUILT_HASH="$(git hash-object --stdin <<<"$BUILT_HASH")"
  [ ! -f "$BUILT_STAMP" ] || had="$(<"$BUILT_STAMP")"
  [ "$had" = "$BUILT_HASH" ] || echo "bin/ci: not timed: its packages had to be built first"
}

built_save() {
  [ ! -d "${BUILT_STAMP%/*}" ] || printf '%s\n' "$BUILT_HASH" >"$BUILT_STAMP"
}
