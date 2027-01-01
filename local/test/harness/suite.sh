#!/usr/bin/env bash
set -euo pipefail

HARNESS="$(cd "$(dirname "${BASH_SOURCE[0]}")/lib" && pwd -P)"
TESTS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${TESTS%/*}"
lang="${APP##*/}"
BIN_STUBS="${MARKED:-${APP%/*}}"
export SHIPPED="$BIN_STUBS"
# shellcheck source=lib/jobs.sh
. "$HARNESS/jobs.sh"
# shellcheck source=lib/harness.sh
. "$HARNESS/harness.sh"

LOADED=" "

load() {
  local name dir
  for name in "$@"; do
    [[ "$LOADED" != *" $name "* ]] || continue
    LOADED+="$name "
    for dir in "$TESTS/bin/lib" "$TESTS/lib" "$HARNESS"; do
      [ ! -f "$dir/$name.sh" ] || break
    done
    # shellcheck source=/dev/null
    . "$dir/$name.sh"
  done
}

before_section() { return 0; }

run_test() {
  WORK="$WORK/$1"
  mkdir -p "$WORK"
  cd "$WORK" || return
  "$1"
}

run_tests() {
  run_all "$WORK/logs" run_test "$@"
}

run_section() {
  WORK="$WORK/$1"
  mkdir -p "$WORK"
  cd "$WORK" || return
  before_section "$1"
  "section_$1" "$lang"
}

run_sections() {
  local leaked
  say "$lang: $*"
  run_all "$WORK/logs" run_section "$@"
  leaked="$(scripts_left "$TMPDIR")"
  [ -z "$leaked" ] || die "$lang scripts left temp files behind: $leaked"
  stop_spin "✓"
}

unset FLOW_CHECKED_APP BIN_PROGRESS
start_work
export UV_CACHE_DIR="${UV_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/uv}"
export XDG_CACHE_HOME="$WORK/cache"
load setup
