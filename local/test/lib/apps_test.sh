#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_apps_folders() {
  say "an app's scripts are in its bin/, the root app's in bin/_root/, and a folder is copied whole"
  local stubs="$WORK/stubs"
  assert_eq "$(with_lib apps scripts_of /repo web) $(with_lib apps scripts_of /repo .)" "/repo/web/bin /repo/bin/_root" \
    "where two apps keep their scripts"
  saying "$WORK/from/deep/tool"
  with_lib apps copy_whole "$WORK/from" "$WORK/one/copy"
  diff -r "$WORK/from" "$WORK/one/copy" >&2 || die "the copy differs from its folder"
  saying "$stubs/cp" "[ \"\$1\" != -cRP ] || exit 1" "exec $(command -v cp) \"\$@\""
  PATH="$stubs:$PATH" with_lib apps copy_whole "$WORK/from" "$WORK/two/copy"
  diff -r "$WORK/from" "$WORK/two/copy" >&2 || die "the copy made file by file differs from its folder"
}

run_tests test_apps_folders
