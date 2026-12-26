#!/usr/bin/env bash

# shellcheck source=../../lib/files.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/files.sh"

at_repo_root || true

lang_changed_files() {
  changed_files
}

shell_listing() {
  read_paths "$@"
  app_listing
}

shell_scripts() {
  local path first shebang='^#!(.*[^[:alnum:]_])?(ba)?sh([^[:alnum:]_]|$)'
  while IFS= read -r path; do
    [ -n "$path" ] && [ -f "$path" ] && [ ! -L "$path" ] || continue
    ! in_sibling_app "$path" || continue
    case "$path" in
      node_modules/* | */node_modules/*) continue ;;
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
