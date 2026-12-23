#!/usr/bin/env bash

BUILT_STAMP=""
BUILT_HASH=""

built_check() {
  local folder="$1" path had=""
  shift
  BUILT_STAMP="$folder/.bin-stubs-built-$(pwd -P | git hash-object --stdin)"
  BUILT_HASH="$(
    printf '%s\n' "${TOOLCHAIN_VERSION:-}"
    for path in "$@"; do
      [ ! -f "$path" ] || printf '%s %s\n' "$path" "$(git hash-object --no-filters -- "$path")"
    done
  )"
  BUILT_HASH="$(git hash-object --stdin <<<"$BUILT_HASH")"
  [ ! -f "$BUILT_STAMP" ] || had="$(<"$BUILT_STAMP")"
  if [ "$had" != "$BUILT_HASH" ] && [ -n "$PASSES_REPORT_TO" ]; then
    printf 'rebuilt\n' >>"$PASSES_REPORT_TO"
  fi
}

built_save() {
  local pid
  for pid in ${STEP_PIDS[@]+"${STEP_PIDS[@]}"}; do
    [ -n "$pid" ] || return 0
  done
  [ ! -d "${BUILT_STAMP%/*}" ] || printf '%s\n' "$BUILT_HASH" >"$BUILT_STAMP"
}
