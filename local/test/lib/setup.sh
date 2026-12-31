#!/usr/bin/env bash

LOCAL="$BIN_STUBS/local"
export PATH="$LOCAL/commands:$PATH"

at() {
  (
    cd "$1" || exit
    shift
    "$@"
  )
}

with_lib() {
  local lib="$1"
  shift
  (
    # shellcheck source=/dev/null
    . "$LOCAL/lib/$lib.sh"
    "$@"
  )
}

home_of() { at "$1" with_lib tmp tmp_home; }

save() {
  git -C "$1" add -A
  git -C "$1" commit -q -m "$2"
}
