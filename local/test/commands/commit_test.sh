#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

commit_json() { jq -r "$1" "$LAST_LOG"; }

commit_case() {
  repo="$(new_repo)"
  with_origin "$repo"
  rule="$repo/.claude/rules/probe.md"
}

commits() {
  : >"$CLAUDE_LOG"
  rm -f "$CLAUDE_LOG.prompt"
  run_log at "$repo" commit "$@" <<<"${COMMIT_MESSAGE-$(message "Add notes.")}"
}

test_commit() {
  say "commit commits a green tree with its message, pushes it and refuses the rest"
  local repo rule sha before args words
  fake_claude
  commit_case
  commits
  assert_rc 1 "commit with no arguments"
  assert_eq "$(commit_json .step)" "usage" "commit with no arguments"
  assert_eq "$(commit_json .detail)" "usage: commit [--no-push] <branch>, with the message on standard input" "the usage"
  for args in "main extra" "--x"; do
    read -r -a words <<<"$args"
    commits "${words[@]}"
    assert_eq "$(commit_json .step)" "usage" "commit given $args"
  done
  commits a/b
  assert_eq "$(commit_json .detail)" "unsafe branch: a/b; it cannot hold a slash" "a branch with a slash"
  COMMIT_MESSAGE="" commits main
  assert_eq "$(commit_json .step)" "message_missing" "an empty message"
  commits main
  assert_eq "$(commit_json .step)" "empty" "a clean tree"

  before="$(git -C "$repo" rev-parse HEAD)"
  printf '\nMore.\n' >>"$repo/notes.md"
  commits typo
  assert_eq "$(commit_json .step)" "branch" "a branch the checkout is not on"
  grep -q "is on main, not typo" <<<"$(commit_json .detail)" || die "the branch refusal did not name both branches"
  saying "$repo/checks/red" 'echo "the red check said no"' 'exit 1'
  commits main
  assert_eq "$(commit_json .step)" "ci" "a red bin/ci"
  grep -q "the red check said no" <<<"$(commit_json .detail)" || die "the red bin/ci output is missing from the detail"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "HEAD after refusals"
  rm "$repo/checks/red"

  mkdir "$repo/deep"
  run_log at "$repo/deep" commit main <<<"$(message "Add notes.")"
  assert_rc 0 "a green commit from a folder of the repo"
  sha="$(commit_json .sha)"
  assert_eq "$sha" "$(git -C "$repo" rev-parse HEAD)" "the printed sha"
  assert_eq "$(git -C "$repo-origin" rev-parse main)" "$sha" "the push to origin"
  assert_eq "$(git -C "$repo" log -1 --format=%B)" "$(message "Add notes.")" "the commit's message"
  assert_eq "$(sessions)" "code " "the reviews of a change that edits no rule"

  printf '\nMore.\n' >>"$repo/notes.md"
  commits --no-push main
  assert_rc 0 "a commit without a push"
  assert_eq "$(git -C "$repo-origin" rev-parse main)" "$sha" "origin after --no-push"
}

test_broken_rule() {
  say "commit stops a change that breaks a rule"
  local repo rule before answer
  fake_claude
  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  printf '\nMore.\n' >>"$repo/notes.md"
  answer='{"rule_file":".claude/rules/work-loop.md","rule_line":"The work-loop rule.","line":"More.","wrong":"It is vague."}'
  FAKE_REVIEW="{\"files\":[{\"path\":\"notes.md\",\"findings\":[$answer]}]}" commits main
  assert_rc 1 "a change that breaks a rule"
  assert_eq "$(commit_json .step)" "review" "a change that breaks a rule"
  grep -qx "  here: notes.md: More." <<<"$(commit_json .detail)" || die "commit did not say what breaks the rule"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "HEAD after a broken rule"
}

refuses_message() {
  COMMIT_MESSAGE="$1" commits main
  assert_eq "$(commit_json .step)" "message" "a message where $2"
  grep -qF "$2; nothing was committed. Write it as .claude/rules/commits.md says:" <<<"$(commit_json .detail)" ||
    die "a message was not refused because $2"
}

test_message() {
  say "commit takes only a sentence, tl;dr, why and what changed, with no co-author"
  local repo rule before good trailer
  fake_claude
  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  printf '\nMore.\n' >>"$repo/notes.md"
  good="$(message "Add notes.")"
  trailer="$(printf '%s-Authored-%s: Robot <robot@example.com>' Co By)"
  refuses_message "$good"$'\n\n'"$trailer" "it names a co-author; the repo's git user is a commit's only author"
  refuses_message "$(message "$(printf 'x%.0s' $(seq 1 100)).")" "its first line is 101 characters (cap 100)"
  refuses_message "$(message "Add notes")" "its first line is not a sentence that ends with a period"
  refuses_message "Add notes." "its first line is not followed by a blank line, tl;dr and a blank line"
  refuses_message $'Add notes.\n\ntl;dr\n\n- notes.md: More.' "nothing after tl;dr says why"
  refuses_message $'Add notes.\n\ntl;dr\n\nA test needs it.' "no line names a file and what changed in it"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "HEAD after refused messages"
}

test_review() {
  say "commit reviews and stamps the rules a change adds or edits"
  local repo rule head shipped=.claude/rules/guard-tests.md
  fake_claude
  commit_case
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  commits main
  assert_rc 0 "a clean rule review"
  grep -qE '^<!-- audited: [0-9a-f]{12} -->$' <<<"$(tail -n 1 "$rule")" || die "a clean review did not stamp the rule"
  assert_eq "$(sessions)" "audit " "a clean review's sessions"
  grep -q -- "--json-schema" "$CLAUDE_LOG" || die "the auditor ran without a findings schema"
  grep -qF '"enum":[".claude/rules/probe.md"]' "$CLAUDE_LOG" || die "the review may name a rule that was not edited"
  ! grep -q "## Changes since the last review" "$CLAUDE_LOG.prompt" || die "a new rule was judged on changed lines only"
  grep -qx "### .claude/rules/work-loop.md" "$CLAUDE_LOG.prompt" || die "the review left out the other rules"

  printf '# By hand\n\nA rule.\n' >"$repo/.claude/rules/by-hand.md"
  stamp-rules "$repo/.claude/rules/by-hand.md"
  commits main
  assert_rc 0 "a rule stamped by hand"
  assert_eq "$(sessions)" "audit " "a rule whose stamp no commit holds"

  perl -0pi -e 's/\n<!-- audited/\n- A probe line.\n<!-- audited/' "$repo/$shipped"
  commits main
  assert_rc 0 "an edit to a reviewed rule"
  grep -q "## Changes since the last review" "$CLAUDE_LOG.prompt" || die "a reviewed rule was not judged on its changed lines"
  grep -qx "+- A probe line." "$CLAUDE_LOG.prompt" || die "the review did not see the changed line"
  git -C "$repo" show "HEAD~1:$shipped" >"$repo/$shipped"
  commits main
  assert_rc 0 "the text bin-stubs shipped put back"
  [ ! -s "$CLAUDE_LOG" ] || die "a rule put back to the text bin-stubs shipped was reviewed again"

  mkdir -p "$repo/app/.claude/rules"
  cp "$repo/$shipped" "$repo/app/.claude/rules/"
  commits main
  assert_rc 0 "a reviewed rule copied to another folder"
  assert_eq "$(sessions)" "audit " "a rule copied to a path no branch holds it at"

  saying "$repo/checks/plant" 'printf "# X\n\nUnreviewed.\n" >.claude/rules/x.md'
  head="$(git -C "$repo" rev-parse HEAD)"
  commits main
  assert_rc 1 "a rule written while the gate ran"
  grep -q "rule audit: .claude/rules/x.md changed after its review" <<<"$(commit_json .detail)" ||
    die "a rule written while the gate ran was not named"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$head" "HEAD after a rule written while the gate ran"
}

conflicted_case() {
  commit_case
  git -C "$repo" switch -q -c side
  printf 'Side.\n' >>"$repo/notes.md"
  save "$repo" side
  git -C "$repo" switch -q main
  printf 'Main.\n' >>"$repo/notes.md"
  printf '# Probe\n\nA rule with no stamp.\n' >"$rule"
  save "$repo" "main moved on"
  git -C "$repo" switch -q side
  run_log git -C "$repo" merge main
  assert_rc 1 "a merge of main that conflicts"
  printf '# Notes\nSide.\nMain.\n' >"$repo/notes.md"
}

test_unchanged() {
  say "commit never reviews a rule the change did not edit"
  local repo rule rules
  fake_claude
  conflicted_case
  commits --no-push side
  assert_rc 0 "a conflicted merge of main"
  assert_eq "$(sessions)" "code " "the reviews of a merge fixed by hand, with a rule that arrived from main"
  assert_eq "$(git -C "$repo" rev-parse HEAD^2)" "$(git -C "$repo" rev-parse main)" "the merge's second parent"

  rules="$repo/.claude/rules"
  mkdir -p "$repo/app/.claude/rules"
  mv "$rules/probe.md" "$repo/app/.claude/rules/probe.md"
  commits --no-push side
  assert_rc 0 "a rule moved to another folder"
  assert_eq "$(sessions)" "" "the review of a rule moved to another folder"

  git -C "$repo" switch -q -c reviewed
  printf '# Kept\n\nA kept rule.\n' >"$rules/kept.md"
  stamp-rules "$rules/kept.md"
  save "$repo" "reviewed on a branch"
  git -C "$repo" switch -q side
  git -C "$repo" merge -q --squash reviewed >/dev/null
  commits --no-push side
  assert_rc 0 "a squash of a branch with a reviewed rule"
  assert_eq "$(sessions)" "" "the review of a rule whose stamped text a commit holds"
}

test_stops() {
  say "commit says why it refused a rule and leaves the rule alone"
  local repo rule before noclaude="" dirs dir
  local finding='[{"file":".claude/rules/probe.md","requirement":"r","offending":"BAD","problem":"says nothing"}]'
  fake_claude
  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  {
    printf '# Probe\n\n'
    seq -f '- Line %g.' 20
  } >"$rule"
  commits main
  assert_eq "$(commit_json .detail)" $'rule audit: over a cap:\n.claude/rules/probe.md: 22 lines (cap 20)' "a rule over a cap"
  assert_eq "$(sessions)" "" "the sessions for a rule over a cap"

  printf '# Probe\n\nA BAD rule.\n' >"$rule"
  FAKE_AUDIT="$finding" commits main
  assert_eq "$(commit_json .detail)" "rule audit: 1 violation(s)
- .claude/rules/probe.md: BAD
  wrong: says nothing
  breaks: r
limits: 20 lines, 2000 characters, 80 characters a line
Fix each one as .claude/rules/rule-authoring.md says, then commit again." "what a refused rule's author is told"
  assert_eq "$(cat "$rule")" $'# Probe\n\nA BAD rule.' "the text of a rule its review faulted"

  FAKE_AUDIT=none commits main
  assert_eq "$(commit_json .detail)" 'rule audit: the auditor session never submitted a verdict
{"type":"result","is_error":false}' "a review with no verdict"

  chmod a-w "$rule"
  commits main
  assert_eq "$(commit_json .detail)" "rule audit: clean, but minting the audit stamp failed" "a rule that cannot be stamped"
  chmod u+w "$rule"

  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    [ -x "$dir/claude" ] || noclaude+="${noclaude:+:}$dir"
  done
  PATH="$noclaude" commits main
  assert_eq "$(commit_json .detail)" "rule audit: claude is not installed, and an edited rule needs its review" "no claude"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "HEAD after refused rules"
}

test_gate() {
  say "commit stops bin/ci at the time its apps are given, and stops it when stopped itself"
  local repo rule hurry="$WORK/hurry" watch=$((90000 + RANDOM))
  fake_claude
  commit_case
  saying "$hurry/sleep" "[ \"\$1\" != \"\$HURRY\" ] || exec /bin/sleep 1" "exec /bin/sleep \"\$@\""
  saying "$repo/checks/slow" "echo \"\$\$\" >\"$WORK/slow-pid\"" 'exec /bin/sleep 30'
  HURRY=300 PATH="$hurry:$PATH" commits main
  assert_eq "$(commit_json .detail)" "gate timed out after 300s" "a slow bin/ci with no .ci-timeout"
  ! ps -p "$(cat "$WORK/slow-pid")" >/dev/null || die "the timed-out bin/ci kept running"
  mkdir "$repo/a" "$repo/b"
  printf 'elsewhere 900\nthis-computer 600\n' >"$repo/a/.ci-timeout"
  printf 'this-computer 100\n' >"$repo/b/.ci-timeout"
  HURRY=1150 PATH="$hurry:$PATH" commits main
  assert_eq "$(commit_json .detail)" "gate timed out after 1150s" "bin/ci bounded by every app's .ci-timeout line"

  rm "$repo/b/.ci-timeout"
  slow_to_stop "$repo/checks/slow"
  printf 'this-computer %s\n' "$((watch * 5))" >"$repo/a/.ci-timeout"
  command_stopped commit "$repo" 3 main <<<"$(message "Add notes.")"
  ! pgrep -f "sleep $((305 + watch * 6))\$" >/dev/null || die "a stopped commit left its timeout watcher running"
}

test_git_fails() {
  say "commit reports what git refused, and commits a branch in its own worktree"
  local repo rule before
  fake_claude
  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" worktree add -q "$repo/.worktrees/feat" -b feat
  printf 'feat\n' >"$repo/.worktrees/feat/feat.txt"
  commits feat
  assert_rc 0 "a worktree commit"
  assert_eq "$(git -C "$repo-origin" rev-parse feat)" "$(commit_json .sha)" "the worktree push"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "the root after a worktree commit"

  printf '\nMore.\n' >>"$repo/notes.md"
  git -C "$repo" remote set-url origin "$WORK/missing.git"
  commits main
  assert_eq "$(commit_json .step)" "push" "a failed push"
  grep -q "^push failed: " <<<"$(commit_json .detail)" || die "a failed push was not reported"
  [ "$(git -C "$repo" rev-parse HEAD)" != "$before" ] || die "a failed push undid the commit"

  printf '\nMore.\n' >>"$repo/notes.md"
  saying "$WORK/hooks/pre-commit" 'echo hook-refused >&2' 'exit 1'
  git -C "$repo" config core.hooksPath "$WORK/hooks"
  commits main
  assert_eq "$(commit_json .step)" "commit" "a refused git commit"
  grep -q "commit failed:.*hook-refused" <<<"$(commit_json .detail)" || die "a refused git commit lost git's reason"

  saying "$repo/checks/lock" "touch \"\$(git rev-parse --git-path index.lock)\""
  commits main
  grep -q "^stage failed:" <<<"$(commit_json .detail)" || die "a failed stage was not reported"
}

run_tests test_commit test_broken_rule test_message test_review test_unchanged test_stops test_gate test_git_fails
