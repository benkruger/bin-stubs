#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"

test_stamp_rules() {
  say "bin/stamp-rules stamps a rule with the hash of its body"
  local rule="$WORK/rule.md" first
  printf '# Rule\n\nA rule.\n\n\n' >"$rule"
  expect_ok "$BIN_STUBS/bin/stamp-rules" "$rule"
  grep -qE '^<!-- audited: [0-9a-f]{12} -->$' "$rule" || die "bin/stamp-rules wrote no stamp"
  [ "$(grep -c 'audited:' "$rule")" -eq 1 ] || die "bin/stamp-rules wrote more than one stamp"
  first="$(cat "$rule")"
  expect_ok "$BIN_STUBS/bin/stamp-rules" "$rule"
  assert_eq "$(cat "$rule")" "$first" "a rule stamped twice"
  printf 'More.\n' >>"$rule"
  expect_ok "$BIN_STUBS/bin/stamp-rules" "$rule"
  [ "$(cat "$rule")" != "$first" ] || die "bin/stamp-rules kept a stamp its body no longer matches"
}

run_tests test_stamp_rules
