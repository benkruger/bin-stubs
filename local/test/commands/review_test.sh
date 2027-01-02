#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

RULE=.claude/rules/work-loop.md

review_case() {
  fake_claude
  repo="$(new_repo)"
  : >"$CLAUDE_LOG"
}

finding() {
  jq -cn --arg rule "$1" --arg line "$2" --arg wrong "$3" \
    --arg file "$RULE" '{rule_file: $file, rule_line: $rule, line: $line, wrong: $wrong}'
}

plans() { FAKE_REVIEW="${1:-}" run_log at "$repo" review plan <<<$'Build a thing.\nAdd a setting\n  nothing reads.'; }

codes() {
  : >"$CLAUDE_LOG"
  git -C "$repo" add -A
  FAKE_REVIEW="${1:-}" run_log at "$repo" review code
}

passes_quietly() {
  assert_rc 0 "$1"
  assert_eq "$(cat "$LAST_LOG")" "" "what a review prints for $1"
}

test_plan() {
  say "review passes a clean plan, and prints every break whose two quotes are real"
  local repo one two false_rule false_line
  review_case
  plans
  passes_quietly "a clean plan"
  assert_eq "$(sessions)" "plan " "the reviewers of a plan"
  grep -qxF "### $RULE" "$CLAUDE_LOG.prompt" || die "the reviewer was not given the rules"
  grep -qx "Add a setting" "$CLAUDE_LOG.prompt" || die "the reviewer was not given the plan"
  grep -qF '.claude/rules/work-loop.md"]' "$CLAUDE_LOG" || die "a finding may name a file that is no rule"

  one="$(finding "The work-loop rule." "Build a thing." "It is vague.")"
  two="$(finding "# work-loop" "Add a setting nothing reads." "Nothing reads it.")"
  false_rule="$(finding "No such rule." "Build a thing." "Made up.")"
  false_line="$(finding "The work-loop rule." "No such line." "Made up.")"
  plans "{\"findings\":[$one,$false_rule,$two,$false_line]}"
  assert_rc 1 "a plan that breaks two rules"
  assert_eq "$(cat "$LAST_LOG")" "review: 2 rules broken
- $RULE: The work-loop rule.
  here: Build a thing.
  wrong: It is vague.
- $RULE: # work-loop
  here: Add a setting nothing reads.
  wrong: Nothing reads it.
Fix each one, then try again. If one is wrong, stop and tell the user which one and why." "the breaks of a plan"
  plans "{\"findings\":[$false_rule,$false_line]}"
  passes_quietly "findings with false quotes"
}

test_code() {
  say "review judges what is staged, less lockfiles and rules, and needs an answer for every file"
  local repo entries
  review_case
  printf 'GENERATED_NAMES=(one.lock two.lock)\n' >>"$repo/checks/bin/guards"
  save "$repo" guards
  mkdir "$repo/app"
  echo one | tee "$repo/one.lock" >"$repo/app/two.lock"
  printf '# New\n\nA new rule.\n' >"$repo/.claude/rules/new.md"
  codes
  passes_quietly "a change of lockfiles and a rule"
  assert_eq "$(sessions)" "" "the reviewers of a change of lockfiles and a rule"

  echo "More." >>"$repo/notes.md"
  echo "Other." >"$repo/other.md"
  codes
  passes_quietly "a clean change"
  assert_eq "$(sessions)" "code " "the reviewers of a change"
  grep -qF '"enum":["notes.md","other.md"]' "$CLAUDE_LOG" || die "the reviewer was not asked for just the files to judge"
  ! grep -q "^+++ .*lock" "$CLAUDE_LOG.prompt" || die "the reviewer was given a lockfile's change"

  entries="{\"path\":\"notes.md\",\"findings\":[$(finding "The work-loop rule." "More." "It says nothing.")]}"
  codes "{\"files\":[$entries]}"
  assert_rc 1 "an answer that leaves a file out"
  assert_eq "$(cat "$LAST_LOG")" "review: the reviewer did not answer for every changed file; try again" "an answer that leaves a file out"
  codes "{\"files\":[{\"path\":\"other.md\",\"findings\":[]},$entries]}"
  assert_rc 1 "a change that breaks a rule"
  assert_eq "$(cat "$LAST_LOG")" "review: 1 rule broken
- $RULE: The work-loop rule.
  here: notes.md: More.
  wrong: It says nothing.
Fix each one, then try again. If one is wrong, stop and tell the user which one and why." "the break in a change"
}

test_main() {
  say "review skips a landing, and judges only the hand-made fix of a merge"
  local repo
  review_case
  git -C "$repo" switch -q -c side
  echo "Side." >>"$repo/notes.md"
  save "$repo" side
  git -C "$repo" switch -q main
  git -C "$repo" merge -q --squash side >/dev/null
  codes
  passes_quietly "a landing"
  assert_eq "$(sessions)" "" "the reviewers of a landing"

  git -C "$repo" reset -q --hard
  echo "Main." >>"$repo/notes.md"
  echo "From main." >"$repo/main.md"
  save "$repo" "main moved on"
  git -C "$repo" switch -q side
  run_log git -C "$repo" merge main
  assert_rc 1 "a merge that conflicts"
  printf '# Notes\nSide.\nMain.\nBy hand.\n' >"$repo/notes.md"
  codes
  passes_quietly "a merge fixed by hand"
  assert_eq "$(sessions)" "code " "the reviewers of a merge fixed by hand"
  grep -qx "+By hand." "$CLAUDE_LOG.prompt" || die "the reviewer was not given the hand-made fix"
  ! grep -q "From main" "$CLAUDE_LOG.prompt" || die "the reviewer was given main's work"
}

test_refusals() {
  say "review fails when it is called wrong or gets no verdict"
  local repo dir dirs noclaude=""
  review_case
  run_log at "$repo" review everything
  assert_rc 2 "a review of an unknown thing"
  run_log at "$repo" review plan </dev/null
  assert_eq "$(cat "$LAST_LOG")" "review: no plan on standard input" "an empty plan"
  plans none
  assert_rc 1 "a reviewer with no verdict"
  grep -qx "review: the reviewer never gave a verdict" "$LAST_LOG" || die "a missing verdict was not named"
  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    [ -x "$dir/claude" ] || noclaude+="${noclaude:+:}$dir"
  done
  PATH="$noclaude" plans
  assert_rc 1 "a review with no claude"
  assert_eq "$(cat "$LAST_LOG")" "review: claude is not installed, and the review needs it" "a review with no claude"
}

run_tests test_plan test_code test_main test_refusals
