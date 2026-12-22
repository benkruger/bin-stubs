#!/usr/bin/env bash

is_ungated() {
  local path="$1" name entry
  name="${path##*/}"
  for entry in "${UNGATED_NAMES[@]}"; do
    [ "$name" = "$entry" ] && return 0
  done
  for entry in "${UNGATED_PATHS[@]+"${UNGATED_PATHS[@]}"}"; do
    [ "$path" = "$entry" ] && return 0
  done
  return 1
}

is_bash_script() {
  local first="" shebang='^#!(.*[^[:alnum:]_])?bash([^[:alnum:]_]|$)'
  case "$1" in
    *.sh | *.bash) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" =~ $shebang ]]
}

is_data() {
  case "$1" in
    *.js | *.mjs | *.cjs | *.jsx | *.ts | *.tsx | *.mts | *.cts | *.css | *.json | *.jsonc | *.json5) return 1 ;;
    public/* | e2e/fixtures/* | tests/copy-list) return 0 ;;
  esac
  [ -s "$1" ] || return 1
  ! LC_ALL=C grep -qI '' "$1"
}
