#!/usr/bin/env bash

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_STUBS="$(cd "$HERE/.." && pwd)"
# shellcheck source=../../bin/lib/cpus.sh
. "$BIN_STUBS/bin/lib/cpus.sh"
# shellcheck source=harness.sh
. "$HERE/lib/harness.sh"
# shellcheck source=coverage.sh
. "$HERE/lib/coverage.sh"

LOADED=" "

load() {
  local name
  for name in "$@"; do
    [[ "$LOADED" != *" $name "* ]] || continue
    LOADED+="$name "
    # shellcheck source=/dev/null
    . "$HERE/lib/$name.sh"
  done
}

unset APP_DIR FLOW_CHECKED_APP ROOT_APP
marked_scripts
SHIPPED="$BIN_STUBS"
start_work
export UV_CACHE_DIR="${UV_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/uv}"
export XDG_CACHE_HOME="$WORK/cache"
clean_audits
shipped_shellcheck

run_test() {
  WORK="$WORK/$1"
  mkdir -p "$WORK"
  cd "$WORK" || return
  "$1"
}

run_tests() {
  run_all "$WORK/logs" run_test "$@"
}

own_advisory_db() {
  local shared="$HOME/.local/share/ruby-advisory-db"
  export BUNDLER_AUDIT_DB="$WORK/ruby-advisory-db"
  [ ! -d "$shared" ] || clone_dir "$shared" "$BUNDLER_AUDIT_DB"
}

run_section() {
  WORK="$WORK/$1"
  mkdir -p "$WORK"
  cd "$WORK" || return
  case "$lang:$1" in
    rails:*) own_advisory_db ;;
    *:toolchain | *:sentinels | *:audit) ;;
    typescript:* | javascript:* | svelte:*) export CHECKED_STEPS=1 ;;
  esac
  "section_$1" "$lang"
}

language_sections() {
  local leaked section
  lang="$1"
  shift
  if [ "$lang" = ios ] && ! on_mac; then
    for section in "$@"; do
      mac_only "ios: $section" || true
    done
    return 0
  fi
  say "$lang: $*"
  run_all "$WORK/logs" run_section "$@"
  leaked="$(scripts_left "$BIN_TMP_RUN")"
  [ -z "$leaked" ] || die "$lang scripts left temp files behind: $leaked"
  stop_spin "✓"
}
