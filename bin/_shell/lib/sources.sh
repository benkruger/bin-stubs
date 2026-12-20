#!/usr/bin/env bash

# shellcheck source=scripts.sh
. "$(dirname "${BASH_SOURCE[0]}")/scripts.sh"
# shellcheck source=../../lib/tmp.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/tmp.sh"

root_vendored() {
  local attrs
  attrs="$(tmp_dir bin-shell-attrs)"
  git init -q "$attrs" && cp .gitattributes "$attrs/" &&
    git -C "$attrs" check-attr --stdin linguist-vendored | awk -F': ' '$3 == "set" || $3 == "true" { print $1 }'
}

shell_sources() {
  local list vendored path
  list="$(shell_scripts | grep -v '^test/' || true)"
  [ -n "$list" ] || return 0
  vendored=""
  if [ "$SHELL_ROOT_APP" -eq 1 ] && [ -f .gitattributes ]; then
    vendored="$(printf '%s\n' "$list" | root_vendored)" || return 1
  fi
  while IFS= read -r path; do
    case $'\n'"$vendored"$'\n' in
      *$'\n'"$path"$'\n'*) continue ;;
    esac
    printf '%s\n' "$path"
  done <<<"$list"
}

is_source() {
  if [ -e "$1" ]; then
    [ -n "$(printf '%s\n' "$1" | shell_sources)" ]
  else
    case "$1" in
      test/* | node_modules/* | */node_modules/*) return 1 ;;
      *) return 0 ;;
    esac
  fi
}

is_test() {
  case "$1" in
    test/*_test.sh) return 0 ;;
    *) return 1 ;;
  esac
}

test_for_source() {
  local base="$1"
  case "$base" in
    *.sh) base="${base%.sh}" ;;
    *.bash) base="${base%.bash}" ;;
  esac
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

shell_tests() {
  git ls-files -z --cached --others --exclude-standard -- test | tr '\0' '\n' | while IFS= read -r path; do
    if is_test "$path" && [ -f "$path" ]; then
      printf '%s\n' "$path"
    fi
  done
}

twin_findings() {
  local path src
  while IFS= read -r path; do
    [ -z "$path" ] || [ -f "$(test_for_source "$path")" ] ||
      printf 'no mirrored test for %s → %s\n' "$path" "$(test_for_source "$path")"
  done < <(shell_listing --all | shell_sources)
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    src="$(source_for_test "$path")"
    if [ ! -f "$src" ] || ! is_source "$src" || [ "$(test_for_source "$src")" != "$path" ]; then
      printf 'no source for test %s\n' "$path"
    fi
  done < <(shell_tests)
}
