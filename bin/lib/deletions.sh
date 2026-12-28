#!/usr/bin/env bash

# shellcheck source=apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/apps.sh"

needs_twin() { return 0; }
is_stray_test() { return 1; }

diff_listing() {
  [ -z "${DIFF_LISTED:-}" ] || return 0
  DIFF_LISTING="$(git diff -z --name-only --no-renames --relative HEAD -- . | tr '\0' '\n')"
  DIFF_LISTED=1
}

changed_listing() {
  local others
  diff_listing
  others="$(git ls-files -z --others --exclude-standard -- . | tr '\0' '\n')"
  printf '%s\n%s\n' "$DIFF_LISTING" "$others" | sort -u | awk '$0 != ".ci-timeout" && $0 !~ /\/\.ci-timeout$/'
}

changed_files() {
  local path listing
  listing="$(changed_listing)"
  while IFS= read -r path; do
    [ -f "$path" ] || continue
    ! in_sibling_app "$path" || continue
    printf '%s\n' "$path"
  done <<<"$listing"
}

deleted_paths() {
  local path
  diff_listing
  while IFS= read -r path; do
    [ -n "$path" ] && [ ! -e "$path" ] || continue
    case "$path" in
      .ci-timeout | */.ci-timeout) continue ;;
    esac
    ! in_sibling_app "$path" || continue
    printf '%s\n' "$path"
  done <<<"$DIFF_LISTING"
}

deleted_twin_findings() {
  local path src twin mirror deleted
  deleted="$(deleted_paths)"
  while IFS= read -r path; do
    if is_test "$path"; then
      src="$(source_for_test "$path")"
      if [ ! -f "$src" ] || ! is_source "$src"; then
        continue
      fi
      needs_twin "$src" || continue
      twin="$(test_for_source "$src")"
      [ -f "$twin" ] || printf 'bin/ci: no mirrored test for %s → %s\n' "$src" "$twin"
    elif is_source "$path"; then
      mirror="$(test_for_source "$path")"
      [ -f "$mirror" ] || continue
      src="$(source_for_test "$mirror")"
      [ -f "$src" ] && is_source "$src" && [ "$(test_for_source "$src")" = "$mirror" ] ||
        printf 'bin/ci: no source for test %s\n' "$mirror"
    fi
  done <<<"$deleted"
}
