#!/usr/bin/env bash

top="$(git -C "${BASH_SOURCE[0]%/*}" rev-parse --show-toplevel)"
# shellcheck source=checks/bin/lib/app.sh
. "${BASH_SOURCE[0]%/*}/app.sh"
root="$top"
cd "$root" || exit 1
OTHER_APPS=()

is_bash_script() {
  local first="" shebang='^#!(.*[^[:alnum:]_])?bash([^[:alnum:]_]|$)'
  case "$1" in
    *.sh | *.bash) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" =~ $shebang ]]
}

is_markdown() { [[ "$1" == *.md ]]; }

needs_tool() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "bin/${0##*/}: $1 is not installed (brew install $1)" >&2
    exit 1
  }
}
