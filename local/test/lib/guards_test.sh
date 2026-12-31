#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

test_guard_value() {
  say "a setting of the repo's checks/bin/guards is read as its bare value"
  mkdir -p checks/bin
  printf '%s\n' 'MAX=20' "WORDS='a|(b)\\b'" 'DIRS=(dist .venv)' >checks/bin/guards
  assert_eq "$(with_lib guards guard_value MAX)" 20 "a number"
  assert_eq "$(with_lib guards guard_value WORDS)" 'a|(b)\b' "a quoted pattern"
  assert_eq "$(with_lib guards guard_value DIRS)" "dist .venv" "a list"
  assert_eq "$(with_lib guards guard_value NONE)" "" "a setting it does not hold"
}

test_rules() {
  say "a rule's caps are the ones the repo's guards set, and its hash leaves its stamp out"
  local rule="$WORK/rule.md" hash repo
  repo="$(new_repo)"
  printf '# Rule\n\nA rule.\n' >"$rule"
  hash="$(with_lib guards rule_hash "$rule")"
  assert_eq "$hash" "$(shasum -a 256 "$rule" | cut -c 1-12)" "the hash of a rule with no stamp"
  printf '<!-- audited: %s -->\n' "$hash" >>"$rule"
  assert_eq "$(with_lib guards rule_hash "$rule")" "$hash" "the hash of a stamped rule"
  assert_eq "$(at "$repo" with_lib guards rule_findings "$rule")" "" "a rule within the caps"
  seq 21 >"$rule"
  assert_eq "$(at "$repo" with_lib guards rule_findings "$rule")" "$rule: 21 lines (cap 20)" "a rule over a cap"
}

run_tests test_guard_value test_rules
