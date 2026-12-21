#!/usr/bin/env bash

SHARED_LAUNCH_CHARS=8000

launch_findings() {
  local root="$1" cap="$2" repo file
  repo="$(mktemp -d "$WORK/launch.XXXXXX")"
  mkdir -p "$repo/.claude/rules"
  while IFS= read -r file; do
    cp "$file" "$repo/.claude/rules/"
  done < <(shared_rules "$root")
  for file in "$root"/*/.claude/rules/*.md; do
    [ ! -f "$file" ] || cp "$file" "$repo/.claude/rules/"
  done
  (
    cd "$repo"
    RULE_LINES=20 RULE_CHARS=2000 RULE_LINE_CHARS=80 CLAUDE_LINES=400 CLAUDE_CHARS=12000 LAUNCH_CHARS="$cap" \
      BACKWARD='^\b$' NARRATIVE='^\b$' perl "$BIN_STUBS/tests/lib/markdown-findings.pl" .claude/rules/*.md
  ) | grep -F "loaded at launch" || true
}

test_launch_rules() {
  say "the rules every repo reads at session start leave room for its own"
  local found plant="$WORK/launch-plant"
  found="$(launch_findings "$BIN_STUBS" "$SHARED_LAUNCH_CHARS")"
  [ -z "$found" ] || die "$found"
  mkdir -p "$plant/.claude/rules" "$plant/rails/.claude/rules"
  {
    printf '# Big\n\n'
    head -c 7990 /dev/zero | tr '\0' 'a'
    printf '\n'
  } >"$plant/.claude/rules/big.md"
  printf '# Own\n\nA rule only this repo follows.\n' >"$plant/.claude/rules/bin-stubs-own.md"
  printf -- '---\npaths:\n  - "**/*.rb"\n---\n# Scoped\n\nA rule for Ruby files.\n' >"$plant/rails/.claude/rules/scoped.md"
  assert_eq "$(launch_findings "$plant" 8000)" "" "rules under the cap beside an own rule and a scoped language rule"
  printf '# Open\n\nNo list.\n' >"$plant/rails/.claude/rules/open.md"
  assert_eq "$(launch_findings "$plant" 8000)" \
    ".claude/rules: 8015 characters in rules loaded at launch (cap 8000); cut a rule or scope it with paths:" \
    "a language rule with no paths: list"
}
