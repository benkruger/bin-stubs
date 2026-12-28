#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"

test_root_shell() {
  say "a root shell app's scripts leave its sibling apps out"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo" shell javascript
  mkdir -p "$repo/test" "$repo/web"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo ok' >"$repo/test/run"
  chmod +x "$repo/test/run"
  printf '{ "name": "web", "private": true }\n' >"$repo/web/package.json"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" 'if true;then' 'echo   x' 'fi' >"$repo/web/loose.sh"
  cp "$repo/web/loose.sh" "$WORK/root-shell-loose.sh"
  run_log "$repo/bin/_shell/ci" --changed --files
  assert_rc 0 "the root shell app's ci --changed --files"
  grep -qx "test/run" "${LAST_LOG}" || die "the root shell app's ci --changed left out its own file"
  grep -q "web/" "${LAST_LOG}" && die "the root shell app's ci --changed listed a sibling app's file"
  expect_ok "$repo/bin/_shell/lint" --all
  expect_ok "$repo/bin/_shell/format" --check --all
  expect_ok "$repo/bin/_shell/format" --all
  cmp -s "$repo/web/loose.sh" "$WORK/root-shell-loose.sh" || die "the root shell app's format rewrote a sibling app's file"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/loose.sh"
  expect_fail "$repo/bin/_shell/lint" --all
  grep -q "In loose.sh line 2" "${LAST_LOG}" || die "the root shell app's lint skipped its own file"
  grep -q "web/loose.sh" "${LAST_LOG}" && die "the root shell app's lint checked a sibling app's file"
  rm "$repo/loose.sh"
  printf '%s\n' 'if then' >"$repo/web/broken.sh"
  expect_ok "$repo/bin/_shell/build"
  printf '%s\n' 'if then' >"$repo/broken.sh"
  expect_fail "$repo/bin/_shell/build"
  grep -q "^broken.sh: line 1" "${LAST_LOG}" || die "the root shell app's build skipped its own file"
  grep -q "web/broken.sh" "${LAST_LOG}" && die "the root shell app's build checked a sibling app's file"
  rm "$repo/broken.sh" "$repo/web/broken.sh"
  mkdir -p "$repo/tools" "$repo/sh/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/sh/test/run"
  chmod +x "$repo/sh/test/run"
  printf '%s\n' 'if true;then' 'echo   x' 'fi' >"$repo/tools/x.sh"
  cp "$repo/tools/x.sh" "$repo/sh/x.sh"
  for path in tools sh; do
    expect_fail "$repo/bin/format" --check "$path"
    assert_eq "$(grep -c '^+++ ' "${LAST_LOG}")" 1 "the diffs bin/format --check $path printed"
    assert_eq "$(row_of suite "$(summary)")" "SKIP" "the repo suite given a shell app's folder with no Markdown"
  done
  for path in tools sh; do
    printf '#Heading\n' >"$repo/$path/README.md"
    expect_fail "$repo/bin/format" --check "$path"
    assert_eq "$(grep -c '^+++ ' "${LAST_LOG}")" 1 "the diffs bin/format --check $path printed beside Markdown"
    assert_eq "$(row_of suite "$(summary)")" "PASS" "the repo suite given a shell app's folder with Markdown"
  done
  expect_ok "$repo/bin/format" sh tools
  for path in tools sh; do
    grep -qx "# Heading" "$repo/$path/README.md" || die "bin/format $path left its Markdown unformatted"
    grep -qx "if true; then" "$repo/$path/x.sh" || die "bin/format $path left its script unformatted"
  done
  mv "$repo/.gitattributes" "$WORK/root-shell.gitattributes"
  run_log "$repo/bin/_shell/test"
  assert_rc 1 "a root shell app's test with a source and no twin"
  grep -qxF "bin/test: no mirrored test for tools/x.sh → test/tools/x_test.sh" "${LAST_LOG}" ||
    die "the root shell app's test passed a source with no twin"
  grep -qF "no mirrored test for bin/_dispatch" "${LAST_LOG}" || die "the root shell app's test passed bin/ unmarked"
  mv "$WORK/root-shell.gitattributes" "$repo/.gitattributes"
  run_log "$repo/bin/_shell/test"
  grep -qF "no mirrored test for bin/" "${LAST_LOG}" && die "the root shell app's test asked for twins of vendored bin/"
  mkdir -p "$repo/test/tools"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/test/tools/x_test.sh"
  chmod +x "$repo/test/tools/x_test.sh"
  expect_ok "$repo/bin/_shell/test"
  grep -qxF "bin/test: 1 passed" "${LAST_LOG}" || die "the root shell app's test did not run its twin"
}

run_tests test_root_shell
