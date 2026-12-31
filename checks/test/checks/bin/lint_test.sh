#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"

test_checks_lint() {
  say "checks/bin/lint runs shellcheck and markdownlint on the files of every app, or on those it is given"
  local repo lint
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^(bin|checks/bin)/'
  lint="$repo/checks/bin/lint"
  expect_ok "$lint"
  mkdir "$repo/web"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/web/go"
  printf '#Heading\n' >"$repo/web/notes.md"
  expect_fail "$lint"
  grep -q "^In web/go line 2:" "${LAST_LOG}" || die "checks/bin/lint did not name the script shellcheck fails"
  grep -q "web/notes.md:1.*MD018" "${LAST_LOG}" || die "checks/bin/lint did not name the page markdownlint fails"
  expect_fail "$lint" web/notes.md
  ! grep -q "web/go" "${LAST_LOG}" || die "checks/bin/lint read a script it was not given"
  expect_ok "$lint" bin/ci
}

run_tests test_checks_lint
