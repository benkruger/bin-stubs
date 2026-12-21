#!/usr/bin/env bash

SHARED_LAUNCH_CHARS=8000

launch_findings() {
  (
    cd "$1"
    RULE_LINES=20 RULE_CHARS=2000 RULE_LINE_CHARS=80 CLAUDE_LINES=400 CLAUDE_CHARS=12000 LAUNCH_CHARS="$2" \
      BACKWARD='^\b$' NARRATIVE='^\b$' perl "$BIN_STUBS/tests/lib/markdown-findings.pl" .claude/rules/*.md
  ) | grep -F "loaded at launch" || true
}

test_launch_rules() {
  say "the rules every repo reads at session start leave room for its own"
  local found repo plant="$WORK/launch-plant"
  repo="$(mktemp -d "$WORK/launch.XXXXXX")"
  copy_listed "$repo" '^\.claude/rules/'
  found="$(launch_findings "$repo" "$SHARED_LAUNCH_CHARS")"
  [ -z "$found" ] || die "$found"
  mkdir -p "$plant/.claude/rules"
  {
    printf '# Big\n\n'
    head -c 7990 /dev/zero | tr '\0' 'a'
    printf '\n'
  } >"$plant/.claude/rules/big.md"
  printf -- '---\npaths:\n  - "**/*.rb"\n---\n# Scoped\n\nA rule for Ruby files.\n' >"$plant/.claude/rules/scoped.md"
  assert_eq "$(launch_findings "$plant" 8000)" "" "rules under the cap beside a scoped language rule"
  printf '# Open\n\nNo list.\n' >"$plant/.claude/rules/open.md"
  assert_eq "$(launch_findings "$plant" 8000)" \
    ".claude/rules: 8015 characters in rules loaded at launch (cap 8000); cut a rule or scope it with paths:" \
    "a language rule with no paths: list"
}
