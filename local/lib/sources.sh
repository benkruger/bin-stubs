#!/usr/bin/env bash

VENDORED="$(git ls-files --cached --others --exclude-standard | git check-attr --stdin linguist-vendored |
  sed -nE 's/: linguist-vendored: (set|true)$//p')"

is_shell() {
  local first="" shebang='^#!(.*[^[:alnum:]_])?(ba)?sh([^[:alnum:]_]|$)'
  case "$1" in
    *.sh | *.bash) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" =~ $shebang ]]
}

is_vendored() { [[ $'\n'"$VENDORED"$'\n' == *$'\n'"$1"$'\n'* ]]; }

shell_script() { is_shell "$1" && ! is_vendored "$1"; }

is_source() {
  [[ "$1" != test/* ]] && shell_script "$1"
}

is_test() {
  [[ "$1" == test/*_test.sh ]] && ! is_vendored "$(source_for_test "$1")"
}

test_for_source() {
  local base="${1%.sh}"
  base="${base%.bash}"
  printf 'test/%s_test.sh\n' "$base"
}

source_for_test() {
  local base="${1#test/}" candidate
  base="${base%_test.sh}"
  for candidate in "$base" "$base.sh" "$base.bash"; do
    if [ -f "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  printf '%s\n' "$base"
}
