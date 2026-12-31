#!/usr/bin/env bash

! declare -F read_paths >/dev/null || return 0

here="$(cd "$(dirname "$0")" && pwd)"
root="${here%/bin*}"
cd "$root" || exit 1

tmp="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/bin.XXXXXX")" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"

tmp_file() { mktemp "$tmp/XXXXXX"; }
tmp_dir() { mktemp -d "$tmp/XXXXXX"; }
kept_dir() { mktemp -d "${tmp%/*}/kept.XXXXXX"; }

if [ -f "$here/lib/toolchain.sh" ]; then
  # shellcheck source=/dev/null
  . "$here/lib/toolchain.sh"
fi

toolchain_ready() { [ -n "${CI:-}" ] || toolchain_check "$root"; }

ready() {
  [ "${FLOW_CHECKED_APP:-}" = "$root" ] || { toolchain_ready && "$here/dependencies" --check; }
}

other_apps() {
  local app
  OTHER_APPS=()
  [ -f .apps ] || return 0
  while IFS= read -r app; do
    [ "$app" = . ] || OTHER_APPS+=(":(exclude)$app")
  done <.apps
}
other_apps

files_in() {
  [ "$#" -gt 0 ] || return 0
  git ls-files -z --cached --others --exclude-standard -- "$@" ${OTHER_APPS[@]+"${OTHER_APPS[@]}"} | tr '\0' '\n'
}

read_paths() {
  local arg script="${0##*/}"
  FIX=0
  CHANGED=0
  ALL_FILES=1
  NAMED=()
  for arg in "$@"; do
    case "$script $arg" in
      "format --fix") FIX=1 ;;
      *" --changed")
        CHANGED=1
        ALL_FILES=0
        ;;
      *" -"*)
        echo "bin/$script: unknown flag: $arg" >&2
        exit 2
        ;;
      *)
        ALL_FILES=0
        NAMED+=("$arg")
        ;;
    esac
  done
  [ "$ALL_FILES" -eq 0 ] || NAMED=(.)
}

check_only() { [ "$FIX" -eq 0 ]; }
checks_settings() { [ "$ALL_FILES$CHANGED" != 00 ]; }

pick_files() {
  local wanted="$1" listing path
  FILES=()
  listing="$(files_in ${NAMED[@]+"${NAMED[@]/#/:(literal)}"})"
  while IFS= read -r path; do
    if [ -f "$path" ] && [ ! -L "$path" ] && "$wanted" "$path"; then
      FILES+=("$path")
    fi
  done <<<"$listing"
}

list_files() {
  local wanted="$1"
  shift
  read_paths "$@"
  pick_files "$wanted"
}
