#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"
# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

SHELL_ROOT_APP=0
if [ "$(pwd -P)" = "$(git rev-parse --show-toplevel 2>/dev/null)" ]; then
  SHELL_ROOT_APP=1
fi

in_nested_app() {
  local top="${1%%/*}"
  [ "$SHELL_ROOT_APP" -eq 1 ] && [ "$top" != "$1" ] && is_app_dir "$PWD/$top"
}

shell_listing() {
  local all=0 arg
  local paths=()
  for arg in "$@"; do
    case "$arg" in
      --all) all=1 ;;
      --check) ;;
      -*)
        echo "bin/${0##*/}: unknown argument: $arg" >&2
        return 2
        ;;
      *) paths+=("$arg") ;;
    esac
  done
  if [ "$all" -eq 1 ]; then
    git ls-files -z --cached --others --exclude-standard -- . | tr '\0' '\n'
  elif [ "${#paths[@]}" -gt 0 ]; then
    named_files "${paths[@]}"
  else
    changed_files --
  fi
}

shell_scripts() {
  local path first shebang='^#!(.*[^[:alnum:]_])?(ba)?sh([^[:alnum:]_]|$)'
  while IFS= read -r path; do
    [ -n "$path" ] && [ -f "$path" ] && [ ! -L "$path" ] || continue
    ! in_nested_app "$path" || continue
    case "$path" in
      .flow-states/* | */.flow-states/* | node_modules/* | */node_modules/*) continue ;;
      *.sh | *.bash)
        printf '%s\n' "$path"
        continue
        ;;
    esac
    first=""
    IFS= read -r first <"$path" || true
    if [[ "$first" =~ $shebang ]]; then
      printf '%s\n' "$path"
    fi
  done
}
