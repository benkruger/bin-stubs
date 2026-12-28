#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
# shellcheck source=../../../bin/lib/guards.sh
. "$BIN_STUBS/bin/lib/guards.sh"

test_guard_value() {
  say "a setting of tests/guards is read as its bare value"
  local GUARDS="$WORK/guards"
  printf '%s\n' 'MAX=20' "WORDS='a|(b)\\b'" 'DIRS=(dist .venv)' >"$GUARDS"
  assert_eq "$(guard_value MAX)" 20 "a number"
  assert_eq "$(guard_value WORDS)" 'a|(b)\b' "a quoted pattern"
  assert_eq "$(guard_value DIRS)" "dist .venv" "a list"
  assert_eq "$(guard_value NONE)" "" "a setting it does not hold"
}

test_rules() {
  say "a rule's caps are the ones tests/guards sets, and its hash leaves its stamp out"
  local rule="$WORK/rule.md" hash
  printf '# Rule\n\nA rule.\n' >"$rule"
  hash="$(rule_hash "$rule")"
  assert_eq "$hash" "$(shasum -a 256 "$rule" | cut -c 1-12)" "the hash of a rule with no stamp"
  printf '<!-- audited: %s -->\n' "$hash" >>"$rule"
  assert_eq "$(rule_hash "$rule")" "$hash" "the hash of a stamped rule"
  assert_eq "$(rule_findings "$rule" | grep ' (cap 80' || true)" "" "a rule within the caps"
  printf '# Rule\n\n%081d\n' 0 >"$rule"
  assert_eq "$(rule_findings "$rule" | grep ' (cap 80')" "$rule:3: 81 characters (cap 80)" "a rule with a line over the cap"
}

run_tests test_guard_value test_rules
