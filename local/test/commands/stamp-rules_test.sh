#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_stamp_rules() {
  say "stamp-rules stamps a rule with the hash of its body"
  local rule="$WORK/rule.md" first
  printf '# Rule\n\nA rule.\n\n\n' >"$rule"
  expect_ok stamp-rules "$rule"
  assert_eq "$(sed -E 's/[0-9a-f]{12}/HASH/' "$rule")" $'# Rule\n\nA rule.\n<!-- audited: HASH -->' "a stamped rule"
  first="$(cat "$rule")"
  expect_ok stamp-rules "$rule"
  assert_eq "$(cat "$rule")" "$first" "a rule stamped twice"
  printf 'More.\n' >>"$rule"
  expect_ok stamp-rules "$rule"
  [ "$(tail -n 1 "$rule")" != "$(tail -n 1 <<<"$first")" ] || die "stamp-rules kept a stamp its body no longer matches"
}

run_tests test_stamp_rules
