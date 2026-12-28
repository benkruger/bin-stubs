#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load commit stopping

commit_json() { jq -r "$1" "${LAST_LOG}"; }

real_ci() { cp "$BIN_STUBS/bin/ci" "$repo/bin/ci"; }

commit_base() {
  local base="$WORK/commit-base" repo
  repo="$(new_repo)"
  prime_repo "$repo" shell
  stand_in_ci "$repo"
  printf '# Notes\n' >"$repo/notes.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m primed
  mkdir -p "$base"
  mv "$repo" "$base/repo"
  git init -q --bare "$base/origin.git"
  git -C "$base/repo" push -q "$base/origin.git" main
}

commit_case() {
  local dir
  dir="$(mktemp -d "$WORK/commit-case.XXXXXX")"
  cp -cR "$WORK/commit-base/." "$dir" 2>/dev/null || cp -R "$WORK/commit-base/." "$dir"
  repo="$dir/repo"
  origin="$dir/origin.git"
  rule="$repo/.claude/rules/probe.md"
  keep "$repo"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" config core.hooksPath .githooks
}

commit_setup() {
  FAKE_CLAUDE="$WORK/fake-claude"
  CLAUDE_LOG="$WORK/claude.log"
  fake_claude "$FAKE_CLAUDE"
  commit_base
  finding='[{"file":".claude/rules/probe.md","requirement":"r","offending":"BAD","problem":"says nothing"}]'
}

test_commit() {
  say "commit"
  local repo origin rule finding sha before
  commit_setup

  commit_case
  commit --
  assert_rc 1 "bin/commit with no arguments"
  assert_eq "$(commit_json .step)" "usage" "bin/commit with no arguments"
  assert_eq "$(commit_json .detail)" "usage: bin/commit [--no-push] <branch>, with the message on standard input" \
    "the usage refusal's detail"
  local args words
  for args in "main extra" "--x"; do
    read -r -a words <<<"$args"
    commit -- "${words[@]}"
    assert_rc 1 "bin/commit given $args"
    assert_eq "$(commit_json .step)" "usage" "bin/commit given $args"
  done
  commit -- a/b
  assert_rc 1 "a branch with a slash"
  assert_eq "$(commit_json .step)" "branch" "a branch with a slash"
  assert_eq "$(commit_json .detail)" "unsafe branch: a/b; it cannot hold a slash" "the unsafe branch refusal's detail"
  COMMIT_MESSAGE="  " commit -- main
  assert_rc 1 "an empty message"
  assert_eq "$(commit_json .step)" "message_missing" "an empty message"

  commit_case
  commit -- main
  assert_rc 1 "a clean tree"
  assert_eq "$(commit_json .step)" "empty" "a clean tree"

  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  printf '\nTypo.\n' >>"$repo/notes.md"
  commit -- typo
  assert_rc 1 "a branch the checkout is not on"
  assert_eq "$(commit_json .step)" "branch" "a branch the checkout is not on"
  grep -q "is on main, not typo" <<<"$(commit_json .detail)" || die "the branch refusal did not name both branches"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "a mismatched branch committed"

  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "the red check said no"' 'exit 1' >"$repo/checks/red"
  chmod +x "$repo/checks/red"
  commit -- main
  assert_eq "$(commit_json .step)" "ci" "a red bin/ci"
  grep -q "the red check said no" <<<"$(commit_json .detail)" || die "the red bin/ci output is missing from the detail"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "a red bin/ci committed"

  commit_case
  printf '\nMore.\n' >>"$repo/notes.md"
  commit -- main
  assert_rc 0 "a green commit"
  sha="$(commit_json .sha)"
  assert_eq "$sha" "$(git -C "$repo" rev-parse HEAD)" "the printed sha"
  assert_eq "$(git -C "$origin" rev-parse main)" "$sha" "the push to origin"
  assert_eq "$(git -C "$repo" log -1 --format=%B)" "$(message "Add notes.")" "the trimmed message"
  [ ! -s "$CLAUDE_LOG" ] || die "claude ran with no rule edited"

  commit_case
  before="$(git -C "$origin" rev-parse main)"
  printf '\nMore.\n' >>"$repo/notes.md"
  commit -- --no-push main
  assert_rc 0 "a commit without a push"
  assert_eq "$(commit_json .sha)" "$(git -C "$repo" rev-parse HEAD)" "the unpushed commit"
  assert_eq "$(git -C "$origin" rev-parse main)" "$before" "--no-push pushed"

  commit_case
  git -C "$repo" config --unset core.hooksPath
  printf '\nArmed.\n' >>"$repo/notes.md"
  commit -- --no-push main
  assert_rc 0 "a commit in a repo whose hooks were never switched on"
  assert_eq "$(git -C "$repo" config --get core.hooksPath)" ".githooks" "the hooks path bin/commit set"
  printf '\nRaw.\n' >>"$repo/notes.md"
  git -C "$repo" add -A
  run_log git -C "$repo" commit -q -m raw
  assert_rc 1 "a raw commit after bin/commit switched the hooks on"

  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  printf '\nRaw.\n' >>"$repo/notes.md"
  git -C "$repo" add -A
  run_log git -C "$repo" commit -q -m raw
  assert_rc 1 "a commit bin/commit did not start"
  grep -q "pre-commit: commit with bin/commit" "${LAST_LOG}" || die "the hook did not name bin/commit"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "a refused commit landed"
}

refuses_message() {
  COMMIT_MESSAGE="$1" commit -- main
  assert_rc 1 "a message where $2"
  assert_eq "$(commit_json .step)" "message" "a message where $2"
  grep -qF "$2; nothing was committed. Write it as .claude/rules/commits.md says:" <<<"$(commit_json .detail)" ||
    die "a message was not refused because $2"
}

test_commit_message() {
  say "commit takes only a sentence, tl;dr, why and what changed, with no co-author"
  local repo origin rule finding before good trailer
  commit_setup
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
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "a refused message committed"
}

test_commit_review() {
  say "commit reviews the rules a change adds or edits"
  local repo origin rule finding head
  commit_setup

  commit_case
  real_ci
  git -C "$repo" switch -q -c work
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  commit -- work
  assert_rc 0 "a clean rule review"
  grep -qE '^<!-- audited: [0-9a-f]{12} -->$' <<<"$(tail -n 1 "$rule")" || die "a clean review did not stamp the rule"
  assert_eq "$(sessions)" "audit " "a clean review's sessions"
  grep -q -- "--json-schema" "$CLAUDE_LOG" || die "the auditor ran without a findings schema"
  grep -qF '"enum":[".claude/rules/probe.md"]' "$CLAUDE_LOG" || die "the review may name a rule that was not edited"
  grep -q "never write it for them" "$CLAUDE_LOG.prompt" || die "the review may write the fix"
  if grep -q "## Changes since the last review" "$CLAUDE_LOG.prompt"; then
    die "a new rule was judged on changed lines only"
  fi

  commit_case
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  "$repo/bin/stamp-rules" "$rule"
  commit -- main
  assert_rc 0 "a rule stamped by hand"
  assert_eq "$(sessions)" "audit " "a rule whose stamp no commit holds"

  commit_case
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  "$repo/bin/stamp-rules" "$rule"
  git -C "$repo" switch -q -c side
  git -C "$repo" add "$rule"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "reviewed on a branch"
  git -C "$repo" switch -q main
  git -C "$repo" show side:.claude/rules/probe.md >"$rule"
  commit -- main
  assert_rc 0 "a rule whose stamped text a commit holds"
  [ ! -s "$CLAUDE_LOG" ] || die "a rule whose stamped text a commit holds was reviewed again"

  commit_case
  perl -0pi -e 's/\n<!-- audited/\n- A probe line.\n<!-- audited/' "$repo/.claude/rules/guard-tests.md"
  commit -- main
  assert_rc 0 "an edit to a reviewed rule"
  grep -q "## Changes since the last review" "$CLAUDE_LOG.prompt" ||
    die "a reviewed rule was not judged on its changed lines"
  grep -qx "### .claude/rules/guard-tests.md" "$CLAUDE_LOG.prompt" ||
    die "a reviewed rule's review left out its file"
  grep -qx "+- A probe line." "$CLAUDE_LOG.prompt" ||
    die "the review did not see the changed line"
  grep -q "never ask for a new file" "$CLAUDE_LOG.prompt" || die "the review may ask for a new file"
  perl -0pi -e 's/\n<!-- audited/\n- One more probe line.\n<!-- audited/' "$repo/.claude/rules/guard-tests.md"
  commit -- main
  assert_rc 0 "a second edit to a reviewed rule"
  git -C "$repo" show HEAD~1:.claude/rules/guard-tests.md >"$repo/.claude/rules/guard-tests.md"
  git -C "$repo" branch old HEAD~1
  commit -- main
  assert_rc 0 "an older reviewed text put back"
  assert_eq "$(sessions)" "audit " "a rule put back to text no branch holding HEAD has"
  git -C "$repo" show HEAD~3:.claude/rules/guard-tests.md >"$repo/.claude/rules/guard-tests.md"
  commit -- main
  assert_rc 0 "the text bin-stubs shipped put back"
  [ ! -s "$CLAUDE_LOG" ] || die "a rule put back to the text bin-stubs shipped was reviewed again"
  mkdir -p "$repo/app/.claude/rules"
  cp "$repo/.claude/rules/script-standards.md" "$repo/app/.claude/rules/"
  commit -- main
  assert_rc 0 "a reviewed rule copied to another folder"
  assert_eq "$(sessions)" "audit " "a rule copied to a path no branch holds it at"

  commit_case
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "# X\n\nUnreviewed.\n" >.claude/rules/x.md' \
    'bin/stamp-rules .claude/rules/x.md' >"$repo/checks/plant"
  chmod +x "$repo/checks/plant"
  printf 'edit\n' >>"$repo/notes.md"
  head="$(git -C "$repo" rev-parse HEAD)"
  commit -- main
  assert_rc 1 "a rule written while the gate ran"
  assert_eq "$(commit_json .step)" "ci" "the step that refuses a rule written while the gate ran"
  grep -q "rule audit: .claude/rules/x.md changed after its review" <<<"$(commit_json .detail)" ||
    die "a rule written while the gate ran was not named"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$head" "HEAD after a rule written while the gate ran"

  commit_case
  rm "$repo/bin/stamp-rules"
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  commit -- main
  assert_rc 1 "a rule edit with no bin/stamp-rules"
  grep -q "bin/stamp-rules is missing or not executable" <<<"$(commit_json .detail)" ||
    die "a rule edit landed unreviewed with bin/stamp-rules gone"

  commit_case
  mkdir -p "$repo/app/.claude/rules"
  printf '# Probe\n\nA probe rule.\n' >"$repo/app/.claude/rules/probe.md"
  commit -- main
  assert_rc 0 "a nested rule review"
  grep -qx "### .claude/rules/guard-tests.md" "$CLAUDE_LOG.prompt" ||
    die "the review of a nested rule left out the root rules"
}

conflicted_case() {
  commit_case
  git -C "$repo" switch -q -c side
  printf 'Side.\n' >>"$repo/notes.md"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -a -m side
  git -C "$repo" switch -q main
  printf 'Main.\n' >>"$repo/notes.md"
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  "$repo/bin/stamp-rules" "$rule"
  printf '# Plain\n\nA rule with no stamp.\n' >"$repo/.claude/rules/plain.md"
  git -C "$repo" add -A
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "main moved on"
  git -C "$repo" switch -q side
  run_log git -C "$repo" merge main
  assert_rc 1 "a merge of main that conflicts"
  printf '# Notes\nSide.\nMain.\n' >"$repo/notes.md"
}

test_commit_unchanged() {
  say "commit never reviews a rule the change did not edit"
  local repo origin rule finding rules
  commit_setup

  conflicted_case
  commit -- --no-push side
  assert_rc 0 "a conflicted merge of main"
  assert_eq "$(sessions)" "" "the review of rules that arrived from main"
  assert_eq "$(git -C "$repo" rev-parse HEAD^2)" "$(git -C "$repo" rev-parse main)" "the merge's second parent"

  conflicted_case
  printf '# Probe\n\nA probe rule, edited.\n' >"$rule"
  commit -- --no-push side
  assert_rc 0 "a conflicted merge of main with a rule edited"
  assert_eq "$(sessions)" "audit " "the review of a rule edited while resolving a merge"
  assert_eq "$(grep -A 2 "^Rule files under audit:" "$CLAUDE_LOG.prompt")" \
    "$(printf 'Rule files under audit:\n- .claude/rules/probe.md\n')" "the rules that review was given"

  commit_case
  rules="$repo/.claude/rules"
  printf '# Plain\n\nA rule with no stamp.\n' >"$rules/plain.md"
  git -C "$repo" add -A
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "a rule already in the repo"
  mv "$rules/guard-tests.md" "$rules/planted-tests.md"
  commit -- main
  assert_rc 0 "a rule renamed"
  assert_eq "$(sessions)" "" "the review of rules whose text did not change"
  mkdir -p "$repo/app/.claude/rules"
  mv "$rules/plain.md" "$repo/app/.claude/rules/plain.md"
  commit -- main
  assert_rc 0 "a rule moved to another folder"
  assert_eq "$(sessions)" "" "the review of a rule moved to another folder"
  git -C "$repo" mv .claude/rules/planted-tests.md .claude/rules/moved-tests.md
  commit -- main
  assert_rc 0 "a rule renamed with git mv"
  assert_eq "$(sessions)" "" "the review of a rule renamed with git mv"
  cp "$rules/moved-tests.md" "$rules/again.md"
  commit -- main
  assert_rc 0 "a second copy of a rule"
  assert_eq "$(sessions)" "audit " "the review of a second copy of a rule"
}

test_commit_caps() {
  say "commit refuses a rule over a cap before any review"
  local repo origin rule finding
  commit_setup

  commit_case
  {
    printf '# Probe\n\n'
    for i in $(seq 1 20); do printf -- '- Line %s.\n' "$i"; done
  } >"$rule"
  commit -- main
  assert_rc 1 "a rule over the line count cap"
  assert_eq "$(commit_json .detail)" "rule audit: .claude/rules/probe.md is over a cap: 22 lines (cap 20)" \
    "a rule over the line count cap"
  assert_eq "$(sessions)" "" "the sessions for a rule over a cap"
  grep -qE '^<!-- audited: ' <<<"$(tail -n 1 "$rule")" && die "a rule over a cap was stamped"

  commit_case
  {
    printf -- '---\npaths:\n  - "src/**"\n  - "lib/**"\n---\n# Probe\n\n'
    for i in $(seq 1 19); do printf -- '- Line %s.\n' "$i"; done
  } >"$rule"
  commit -- main
  assert_rc 1 "a scoped rule over the line count cap"
  assert_eq "$(commit_json .detail)" "rule audit: .claude/rules/probe.md is over a cap: 21 lines (cap 20)" \
    "a scoped rule over the line count cap, its paths: list not counted"

  commit_case
  {
    printf -- '---\npaths:\n  - "src/**"\n  - "lib/**"\n---\n# Probe\n\n'
    for i in $(seq 1 18); do printf -- '- Line %s.\n' "$i"; done
  } >"$rule"
  commit -- main
  assert_rc 0 "a scoped rule at the line count cap"
  grep -qE '^<!-- audited: ' <<<"$(tail -n 1 "$rule")" || die "bin/commit counted a rule's paths: list toward its line cap"

  commit_case
  printf '# Probe\n\n- %s\n' "$(printf 'wide%.0s' $(seq 1 30))" >"$rule"
  commit -- main
  assert_rc 1 "a rule with a line over the line cap"
  assert_eq "$(commit_json .detail)" "rule audit: .claude/rules/probe.md is over a cap: line 3: 122 characters (cap 80)" \
    "a rule with a line over the line cap"

  commit_case
  printf '# Probe\n\nA BAD rule.\n' >"$rule"
  sed 's/^MAX_RULE_CHARS=2000$/MAX_RULE_CHARS=20/' "$repo/tests/guards" >"$WORK/guards.capped"
  cat "$WORK/guards.capped" >"$repo/tests/guards"
  commit -- main
  assert_rc 1 "a rule one character over the cap tests/guards sets"
  assert_eq "$(commit_json .detail)" "rule audit: .claude/rules/probe.md is over a cap: 21 characters (cap 20)" \
    "a rule one character over the cap, its final newline counted"

  commit_case
  printf '# Probe\n\nA BAD rule →.\n' >"$rule"
  sed 's/^MAX_RULE_CHARS=2000$/MAX_RULE_CHARS=23/' "$repo/tests/guards" >"$WORK/guards.capped"
  cat "$WORK/guards.capped" >"$repo/tests/guards"
  commit -- main
  assert_rc 0 "a rule within the cap in characters but over it in bytes"
  grep -qE '^<!-- audited: ' <<<"$(tail -n 1 "$rule")" ||
    die "bin/commit refused a rule within the cap, counting bytes not characters"
}

test_commit_stops() {
  say "commit says what its rule review found and leaves the rule alone"
  local repo origin rule finding missed="" noclaude dirs dir before
  commit_setup

  commit_case
  before="$(git -C "$repo" rev-parse HEAD)"
  printf '# Probe\n\nA BAD rule.\n' >"$rule"
  commit FAKE_AUDIT="$finding" -- main
  assert_rc 1 "a rule its review faulted"
  assert_eq "$(commit_json .detail)" "rule audit: 1 violation(s)
- .claude/rules/probe.md: BAD
  wrong: says nothing
  breaks: r
limits: 20 lines, 2000 characters, 80 characters a line
Fix each one as .claude/rules/rule-authoring.md says, then commit again." "what a refused rule's author is told"
  assert_eq "$(cat "$rule")" $'# Probe\n\nA BAD rule.' "the text of a rule its review faulted"
  assert_eq "$(sessions)" "audit " "the sessions for a rule its review faulted"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "HEAD after a rule its review faulted"
  printf '# Probe\n\nA GOOD rule.\n' >"$rule"
  commit -- main
  assert_rc 0 "a rule its author fixed"

  commit_case
  printf '# Probe\n\nA BAD rule.\n' >"$rule"
  commit FAKE_AUDIT=none -- main
  [ "$(commit_json .detail)" = 'rule audit: the auditor session never submitted a verdict
{"type":"result","is_error":false}' ] || missed+=" [no verdict]"

  commit_case
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$repo/bin/stamp-rules"
  commit -- main
  [ "$(commit_json .detail)" = "rule audit: clean, but minting the audit stamp failed" ] || missed+=" [stamp failed]"

  commit_case
  printf '# Probe\n\nA probe rule.\n' >"$rule"
  noclaude=""
  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    [ -x "$dir/claude" ] || noclaude+="${noclaude:+:}$dir"
  done
  commit PATH="$noclaude" -- main
  [ "$(commit_json .detail)" = "rule audit: claude is not installed, and an edited rule needs its review" ] ||
    missed+=" [no claude]"
  [ -z "$missed" ] || die "a stopped review did not say why:$missed"
}

test_commit_gate() {
  say "commit bounds the gate, pushes and commits from a worktree"
  local repo origin rule finding before pidfile tries=0 hurry patient host watch
  commit_setup

  commit_case
  pidfile="$WORK/slow-pid"
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "echo \"\$\$\" >\"$pidfile\"" 'exec sleep 30' >"$repo/checks/slow"
  chmod +x "$repo/checks/slow"
  patient="$WORK/patient"
  mkdir -p "$patient"
  cat >"$patient/sleep" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [ "\$1" = 1 ]; then
  for _ in \$(seq 1 1200); do
    [ ! -s "$pidfile" ] || break
    /bin/sleep 0.05
  done
fi
exec /bin/sleep "\$@"
EOF
  chmod +x "$patient/sleep"
  commit FLOW_CI_TIMEOUT_MS=1000 PATH="$patient:$FAKE_CLAUDE:$PATH" -- main
  assert_eq "$(commit_json .detail)" "gate timed out after 1s" "a slow bin/ci"
  [ -s "$pidfile" ] || die "the slow check never started"
  while ps -p "$(cat "$pidfile")" >/dev/null; do
    tries=$((tries + 1))
    [ "$tries" -le 50 ] || die "the timed-out bin/ci kept running"
    sleep 0.1
  done

  commit_case
  mkdir -p "$repo/checks"
  slow_to_stop "$repo/checks/slow"
  watch=$((90000 + RANDOM))
  stopped_clean "bin/commit" TERM "$(tmp_home "$repo")" 3 env PATH="$FAKE_CLAUDE:$PATH" FAKE_CLAUDE_LOG="$CLAUDE_LOG" \
    FLOW_CI_TIMEOUT_MS="$((watch * 1000))" "$repo/bin/commit" main <<<"$(message "Add notes.")"
  ! pgrep -f "sleep $watch\$" >/dev/null || die "an interrupted bin/commit left its timeout watcher running"

  hurry="$WORK/hurry"
  mkdir -p "$hurry"
  cat >"$hurry/sleep" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ "$1" != 300 ] || exit 0
exec /bin/sleep "$@"
EOF
  chmod +x "$hurry/sleep"
  commit_case
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'sleep 1' >"$repo/checks/slow"
  chmod +x "$repo/checks/slow"
  commit FLOW_CI_TIMEOUT_MS= PATH="$hurry:$FAKE_CLAUDE:$PATH" -- main
  assert_eq "$(commit_json .detail)" "gate timed out after 300s" "bin/ci with no .ci-timeout"
  commit_case
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'sleep 1' >"$repo/checks/slow"
  chmod +x "$repo/checks/slow"
  printf 'elsewhere 1 600\n' >"$repo/.ci-timeout"
  commit FLOW_CI_TIMEOUT_MS= PATH="$hurry:$FAKE_CLAUDE:$PATH" -- main
  assert_eq "$(commit_json .detail)" "gate timed out after 300s" "bin/ci with another machine's .ci-timeout line"
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  [ -n "$host" ] || die "this machine gave bin/_ci-timeout no id"
  printf '%s 1 600\n' "$host" >>"$repo/.ci-timeout"
  perl -pi -e 's/!= 300 \]/!= 1025 ]/' "$hurry/sleep"
  commit FLOW_CI_TIMEOUT_MS= PATH="$hurry:$FAKE_CLAUDE:$PATH" -- main
  assert_eq "$(commit_json .detail)" "gate timed out after 1025s" "bin/ci bounded by this machine's .ci-timeout line"
  commit_case
  mkdir -p "$repo/checks" "$repo/a" "$repo/b"
  printf '%s\n' '#!/usr/bin/env bash' 'sleep 1' >"$repo/checks/slow"
  chmod +x "$repo/checks/slow"
  printf '%s 1 600\n' "$host" >"$repo/a/.ci-timeout"
  printf '%s 2 100\n' "$host" >"$repo/b/.ci-timeout"
  perl -pi -e 's/!= 1025 \]/!= 1150 ]/' "$hurry/sleep"
  commit FLOW_CI_TIMEOUT_MS= PATH="$hurry:$FAKE_CLAUDE:$PATH" -- main
  assert_eq "$(commit_json .detail)" "gate timed out after 1150s" "bin/ci bounded by every app's .ci-timeout line"

  commit_case
  printf '\nMore.\n' >>"$repo/notes.md"
  git -C "$repo" remote set-url origin "$WORK/missing.git"
  before="$(git -C "$repo" rev-parse HEAD)"
  commit -- main
  assert_eq "$(commit_json .step)" "push" "a failed push"
  grep -q "^push failed: " <<<"$(commit_json .detail)" || die "no push detail"
  [ "$(git -C "$repo" rev-parse HEAD)" != "$before" ] || die "a failed push undid the commit"

  commit_case
  git -C "$repo" worktree add -q "$repo/.worktrees/feat" -b feat
  printf 'feat\n' >"$repo/.worktrees/feat/feat.txt"
  before="$(git -C "$repo" rev-parse HEAD)"
  commit -- feat
  assert_rc 0 "a worktree commit"
  assert_eq "$(git -C "$origin" rev-parse feat)" "$(commit_json .sha)" "the worktree push"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$before" "the worktree commit landed in the root"
}

test_commit_failures() {
  say "commit reports a refused git commit"
  local repo origin rule finding
  commit_setup

  commit_case
  echo "more" >>"$repo/notes.md"
  mkdir -p "$repo/refusing-hooks"
  printf '%s\n' '#!/usr/bin/env bash' 'echo hook-refused >&2' 'exit 1' >"$repo/refusing-hooks/pre-commit"
  chmod +x "$repo/refusing-hooks/pre-commit"
  git -C "$repo" config core.hooksPath refusing-hooks
  commit -- main
  assert_eq "$(commit_json .step)" "commit" "a refused git commit"
  grep -q "commit failed:" <<<"$(commit_json .detail)" || die "a refused git commit was not reported"
  grep -q "hook-refused" <<<"$(commit_json .detail)" || die "a refused git commit lost git's reason"

  commit_case
  echo "more" >>"$repo/notes.md"
  cat >"$repo/bin/ci" <<'EOF'
#!/usr/bin/env bash
touch "$(git rev-parse --git-path index.lock)"
EOF
  commit -- main
  assert_eq "$(commit_json .step)" "commit" "a stage that failed"
  grep -q "^stage failed:" <<<"$(commit_json .detail)" || die "a failed stage was not reported"
  grep -q "index.lock" <<<"$(commit_json .detail)" || die "a failed stage lost git's reason"
}

test_commit_shipped_rules() {
  say "commit does not review again a rule that arrived from bin-stubs unchanged"
  local repo shipped=.claude/rules/work-loop.md
  commit_setup

  commit_case
  git -C "$repo" rm -q --cached "$shipped"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "before the rule arrived"
  commit -- --no-push main
  assert_rc 0 "a commit that adds a rule from bin-stubs as shipped"
  [ ! -s "$CLAUDE_LOG" ] || die "a rule from bin-stubs, unchanged, was reviewed again"
  git -C "$repo" ls-files --error-unmatch "$shipped" >/dev/null 2>&1 || die "the commit left the rule out"

  commit_case
  git -C "$repo" rm -q --cached "$shipped"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "before the rule arrived"
  perl -0pe 's/\n<!-- audited: [0-9a-f]{12} -->\n\z/\n- A line this repo added.\n/' "$repo/$shipped" >"$WORK/edited-rule"
  cp "$WORK/edited-rule" "$repo/$shipped"
  "$repo/bin/stamp-rules" "$repo/$shipped"
  commit -- --no-push main
  assert_rc 0 "a commit that adds a rule from bin-stubs with a line changed"
  assert_eq "$(sessions)" "audit " "the review of a rule from bin-stubs that changed"

  commit_case
  git -C "$repo" rm -q --cached "$shipped"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "before the rule arrived"
  rm "$repo/tests/copy-list"
  commit -- --no-push main
  assert_rc 0 "a commit that adds a stamped rule in a repo with no list"
  assert_eq "$(sessions)" "audit " "the review of a new rule no list names"
}

run_tests test_commit test_commit_message test_commit_review test_commit_unchanged test_commit_caps test_commit_stops test_commit_gate test_commit_failures test_commit_shipped_rules
