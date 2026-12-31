#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"

test_checks_format() {
  say "checks/bin/format reports unformatted bash, and with --fix rewrites the bash and Markdown of every app"
  local repo format
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^(bin|checks/bin)/'
  format="$repo/checks/bin/format"
  expect_ok "$format"
  mkdir "$repo/web"
  printf '%s\n' '#!/usr/bin/env bash' 'if true;then' 'echo   x' 'fi' >"$repo/web/go"
  printf '#Heading\n' | tee "$repo/web/notes.md" >"$repo/other.md"
  expect_fail "$format"
  grep -qx "+++ web/go" "${LAST_LOG}" || die "checks/bin/format did not name the unformatted script"
  expect_ok "$format" web/notes.md
  expect_ok "$format" --fix web
  assert_eq "$(sed -n 2p "$repo/web/go")" "if true; then" "a script after --fix"
  assert_eq "$(cat "$repo/web/notes.md")" "# Heading" "a page after --fix"
  assert_eq "$(cat "$repo/other.md")" "#Heading" "a page --fix was not given"
  expect_ok "$format"
  saying "$WORK/stub/markdownlint-cli2" 'echo "could not start"' 'exit 2'
  run_log env PATH="$WORK/stub:$PATH" "$format" --fix
  assert_rc 2 "checks/bin/format --fix with a markdownlint that cannot start"
  grep -qx "could not start" "${LAST_LOG}" || die "checks/bin/format hid what markdownlint said"
}

run_tests test_checks_format
