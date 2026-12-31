#!/usr/bin/env bash

scripts_of() {
  case "$2" in
    .) printf '%s/bin/_root\n' "$1" ;;
    *) printf '%s/%s/bin\n' "$1" "$2" ;;
  esac
}

copy_whole() {
  mkdir -p "${2%/*}"
  cp -cRP "$1" "$2" 2>/dev/null && return 0
  rm -rf "$2"
  cp -RP "$1" "$2"
}

own_venvs() {
  local copy="$1" app own
  while IFS= read -r app; do
    own="$(scripts_of "$copy" "$app")/_own_venv"
    [ ! -x "$own" ] || "$own" >/dev/null 2>&1 </dev/null || true
  done <"$copy/.apps"
}
