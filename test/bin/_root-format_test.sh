#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"

test_repo_tools() {
  mac_only test_repo_tools || return 0
  say "the repo-level format names a tool that is not installed"
  local repo bin="$WORK/no-tools"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo" shell
  mkdir -p "$bin"
  ln -s "$(command -v bash)" "$bin/bash"
  printf '# Notes\n' >"$repo/notes.md"
  run_log env PATH="$bin:/usr/bin:/bin" "$repo/bin/_root-format" notes.md
  assert_rc 1 "the repo-level format with no markdownlint-cli2"
  grep -qxF "bin/format: markdownlint-cli2 is not installed (brew install markdownlint-cli2)" "${LAST_LOG}" ||
    die "the repo-level format did not say markdownlint-cli2 is missing"
  run_log env PATH="$bin:/usr/bin:/bin" "$repo/bin/_root-format"
  assert_rc 1 "the repo-level format with no shfmt"
  grep -qxF "bin/format: shfmt is not installed (brew install shfmt)" "${LAST_LOG}" ||
    die "the repo-level format did not say shfmt is missing"
}

test_root_format() {
  say "repo-level format"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'if true;then' 'echo   "messy"' 'fi' >"$repo/messy"
  chmod +x "$repo/messy"
  printf '%s\n' 'if true;then' 'echo   "sourced"' 'fi' >"$repo/sourced.sh"
  printf '%s\n' '# Notes' '' '#Heading without a space' >"$repo/notes.md"
  expect_fail "$repo/bin/format" --check
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "format --check passed an unformatted script"
  grep -q "sourced.sh" "${LAST_LOG}" || die "format --check skipped a .sh file with no shebang"
  grep -qx "if true;then" "$repo/messy" || die "bin/format --check rewrote the script"
  grep -qx "#Heading without a space" "$repo/notes.md" || die "bin/format --check rewrote the Markdown"
  mkdir -p "$repo/a/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'true' >"$repo/a/test/run"
  chmod +x "$repo/a/test/run"
  expect_ok "$repo/bin/format" a/test/run
  grep -qE '^  suite +: SKIP$' "${LAST_LOG}" || die "bin/format on an app's file ran the repo-level formatter"
  grep -qx "if true;then" "$repo/messy" || die "bin/format on an app's file rewrote a repo-level script"
  printf '#Heading\n' >"$repo/a/README.md"
  expect_ok "$repo/bin/format" a/README.md
  grep -qx "# Heading" "$repo/a/README.md" || die "bin/format left an app's Markdown file unformatted"
  mkdir -p "$repo/tests"
  printf '%s\n' 'if true;then' 'echo   "tests"' 'fi' >"$repo/tests/x.sh"
  expect_ok "$repo/bin/format" tests
  grep -qx "if true; then" "$repo/tests/x.sh" || die "bin/format left a folder it was given unformatted"
  grep -qx "if true;then" "$repo/messy" || die "bin/format tests rewrote a script outside it"
  rm -r "$repo/tests"
  expect_ok "$repo/bin/format" notes.md
  assert_eq "$(row_of suite "$(summary)")" "PASS" "bin/format on a repo-level file"
  grep -qx "#Heading without a space" "$repo/notes.md" && die "bin/format notes.md left it unformatted"
  grep -qx "if true;then" "$repo/messy" || die "bin/format notes.md rewrote a script it was not given"
  printf '%s\n' '# Notes' '' '#Heading without a space' >"$repo/notes.md"
  rm -r "$repo/a"
  printf '{ broken\n' >"$repo/.markdownlint.jsonc"
  expect_fail "$repo/bin/format"
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "format hid a markdownlint failure"
  rm "$repo/.markdownlint.jsonc"
  expect_ok "$repo/bin/format"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "format runs the repo-level formatter"
  grep -qx "if true; then" "$repo/messy" || die "bin/format did not reformat the script"
  grep -qx "if true; then" "$repo/sourced.sh" || die "bin/format did not reformat a .sh file with no shebang"
  grep -qx "## Heading without a space" "$repo/notes.md" ||
    grep -qx "# Heading without a space" "$repo/notes.md" ||
    die "bin/format did not fix the Markdown"
}

run_tests test_root_format test_repo_tools
