#!/usr/bin/env bash

# shellcheck source=../../lib/files.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/files.sh"

at_repo_root || true

shell_script() {
  local first="" shebang='^#!(.*[^[:alnum:]_])?(ba)?sh([^[:alnum:]_]|$)'
  case "$1" in
    *.sh | *.bash) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" =~ $shebang ]]
}
