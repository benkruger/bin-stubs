#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load audit

test_audit_items() {
  say "the audit lists every item to answer, and answers those a script can"
  local repo finder check
  repo="$(audited_repo)"
  finder="$(copy_finder)"
  PATH="/usr/bin:/bin" run_log "$BIN_STUBS/$AUDIT_SKILL/items" "$repo" architecture
  assert_rc 1 "a computer with no jscpd"
  grep -q "jscpd, which finds copied code, is not installed; run brew install jscpd" "${LAST_LOG}" || die "a missing jscpd was not named"
  PATH="$finder:$PATH" expect_ok "$BIN_STUBS/$AUDIT_SKILL/items" "$repo" architecture
  cat >"$WORK/want" <<'WANT'
1.1|bin/tool|1-9|copied in bin/twice:2-10
1.2|README.md|4|`bin/ci; always` fails a bad file;
1.2|README.md|4|the rest pass.
1.2|README.md|4|It runs twice.
1.3|bin/_python/ci|2|tally|pass
1.3|bin/_python/ci|3|by_name_one|pass
1.3|bin/_python/ci|4|by_name_two|pass
1.3|bin/tally|2|tally|pass
1.3|bin/tool|2|used|pass
1.3|bin/tool|3|idle|fail
1.3|bin/tool|4|by_name_all|pass
1.3|bin/tool|7|layer|pass
1.3|test/lib/twice.sh|2|test_twice|fail
1.3|tests/lib/lists.pl|1|lonely|fail
WANT
  assert_eq "$(tr '\t' '|' <"${LAST_LOG}")" "$(cat "$WORK/want")" "the Architecture items of a small repo"
  expect_ok "$BIN_STUBS/$AUDIT_SKILL/items" "$repo" simplify
  for check in 1 2 3 4 5 6; do
    printf "2.$check|%s|1|the whole file\n" .gitattributes .gitignore bin/_python/ci bin/tally bin/tool bin/twice \
      made.py test/lib/plant.sh test/lib/twice.sh tests/lib/lists.pl
  done >"$WORK/want"
  assert_eq "$(tr '\t' '|' <"${LAST_LOG}")" "$(cat "$WORK/want")" "the Simplify items of a small repo"
}

run_tests test_audit_items
