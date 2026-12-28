#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load commit

test_merge() {
  say "bin/merge squashes a branch onto main through bin/commit"
  local repo origin wt base
  repo="$(new_repo)"
  keep "$repo"
  origin="$WORK/merge-origin.git"
  prime_repo "$repo"
  stand_in_ci "$repo"
  printf '# Notes\n' >"$repo/notes.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m primed
  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main

  run_log "$repo/bin/merge"
  assert_rc 2 "bin/merge with no arguments"
  run_log "$repo/bin/merge" a/b <<<'Land nothing'
  assert_rc 1 "a branch with a slash"
  grep -qx "bin/merge: unsafe branch name: 'a/b'; it cannot hold a slash" "${LAST_LOG}" || die "bin/merge took an unsafe branch name"
  run_log "$repo/bin/merge" main <<<'Land nothing'
  assert_rc 1 "merging main"
  grep -qx "bin/merge: unsafe branch name: 'main'" "${LAST_LOG}" || die "bin/merge took main as a branch"
  run_log "$repo/bin/merge" nosuch <<<'Land nothing'
  assert_rc 1 "a missing branch"
  grep -q "no branch nosuch" "${LAST_LOG}" || die "a missing branch was not refused"
  expect_ok "$repo/bin/start" feature
  assert_eq "$(git -C "$repo" config --get core.hooksPath)" ".githooks" "the hooks path bin/start set"
  wt="$repo/.worktrees/feature"
  run_log "$repo/bin/merge" feature <<<"$(message "Land nothing.")"
  assert_rc 1 "a branch with nothing new"
  grep -q "no changes to commit" "${LAST_LOG}" || die "an empty branch was not refused"

  printf '\nFeature.\n' >>"$wt/notes.md"
  expect_ok "$wt/bin/commit" --no-push feature <<<"$(message "Add the feature.")"
  printf '# Other\n' >"$repo/other.md"
  expect_ok "$repo/bin/commit" main <<<"$(message "Move main.")"
  run_log "$repo/bin/merge" feature <<<"$(message "Land the feature.")"
  assert_rc 1 "main moved on"
  grep -q "main has moved on since feature started" "${LAST_LOG}" || die "a stale branch was not refused"
  grep -qF "run git merge main, and only if that stops on a conflict, fix it and run bin/commit; then land feature again" \
    "${LAST_LOG}" || die "a stale branch was not told what to run: $(cat "${LAST_LOG}")"
  git -C "$wt" merge -q --no-edit main
  [ -z "$(git -C "$wt" status --porcelain)" ] || die "a clean merge of main left something for bin/commit"

  base="$(git -C "$repo" rev-parse HEAD)"
  expect_ok "$repo/bin/merge" feature <<<"$(message "Land the feature.")"
  assert_eq "$(git -C "$repo" log -1 --format=%s)" "Land the feature." "the squash's message"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$repo" rev-parse 'HEAD^{tree}')" "$(git -C "$repo" rev-parse 'feature^{tree}')" "the squash's tree"
  assert_eq "$(git -C "$origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "a landed merge left the root dirty"

  git -C "$wt" merge -q --no-edit main
  mkdir -p "$wt/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$wt/checks/red"
  chmod +x "$wt/checks/red"
  git -C "$wt" add -A
  git -C "$wt" -c core.hooksPath=/dev/null commit -q -m "red"
  base="$(git -C "$repo" rev-parse HEAD)"
  run_log "$repo/bin/merge" feature <<<"$(message "Land a red feature.")"
  assert_rc 1 "a red squash"
  grep -q "did not land; main is back where it was" "${LAST_LOG}" || die "a red squash did not say it was undone"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$base" "a red squash committed"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "a red squash left the root dirty"

  git -C "$wt" rm -q checks/red
  printf '\nPushed later.\n' >>"$wt/notes.md"
  git -C "$wt" add -A
  git -C "$wt" -c core.hooksPath=/dev/null commit -q -m "green"
  printf '%s\n' '#!/bin/sh' 'exit 1' >"$origin/hooks/pre-receive"
  chmod +x "$origin/hooks/pre-receive"
  run_log "$repo/bin/merge" feature <<<"$(message "Land a feature the remote refuses.")"
  assert_rc 1 "a squash whose push failed"
  grep -q "did not land; main is back where it was" "${LAST_LOG}" || die "a refused push did not say it was undone"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$base" "a refused push left its squash on main"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "a refused push left the root dirty"
  rm "$origin/hooks/pre-receive"

  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' "touch \"$WORK/merge-hung\"" 'sleep 30' >"$repo/checks/hang"
  chmod +x "$repo/checks/hang"
  printf 'checks/hang\n' >>"$repo/.git/info/exclude"
  perl -e 'setpgrp(0, 0); exec @ARGV' "$repo/bin/merge" feature <<<"$(message "Land a feature cut short.")" \
    >"$WORK/merge-cut.log" 2>&1 &
  local cut="$!" tries=0
  until [ -e "$WORK/merge-hung" ]; do
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || die "bin/merge never reached bin/ci"
    sleep 0.1
  done
  kill -TERM -- "-$cut"
  wait "$cut" || true
  grep -q "interrupted; feature did not land and main is back where it was" "$WORK/merge-cut.log" ||
    die "an interrupted bin/merge did not say it was undone"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$base" "an interrupted merge's main"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "an interrupted merge left the squash staged"
  rm "$repo/checks/hang"

  git -C "$repo" switch -q -c rootwork
  printf '\nRoot work.\n' >>"$repo/notes.md"
  expect_ok "$repo/bin/commit" --no-push rootwork <<<"$(message "Add root work.")"
  echo "dirty" >"$repo/scratch.txt"
  run_log "$repo/bin/merge" rootwork <<<"$(message "Land root work.")"
  assert_rc 1 "a dirty root on the branch"
  grep -q "the repo root has uncommitted changes" "${LAST_LOG}" || die "a dirty root on the branch was not refused"
  assert_eq "$(git -C "$repo" branch --show-current)" rootwork "the root after a refused merge"
  rm "$repo/scratch.txt"
  git -C "$repo" branch -q other
  git -C "$repo" switch -q other
  run_log "$repo/bin/merge" rootwork <<<"$(message "Land root work.")"
  assert_rc 1 "a root on another branch"
  grep -q "is on other, not main" "${LAST_LOG}" || die "a root on another branch was not refused"
  git -C "$repo" switch -q rootwork
  expect_ok "$repo/bin/merge" rootwork <<<"$(message "Land root work.")"
  assert_eq "$(git -C "$repo" branch --show-current)" main "the root after landing its own branch"
  assert_eq "$(git -C "$repo" log -1 --format=%s)" "Land root work." "the squash from the root's branch"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main from the root's branch"

  git -C "$repo" remote remove origin
  git -C "$repo" switch -q -c localwork
  printf '\nLocal work.\n' >>"$repo/notes.md"
  expect_ok "$repo/bin/commit" --no-push localwork <<<"$(message "Add local work.")"
  base="$(git -C "$repo" rev-parse main)"
  expect_ok "$repo/bin/merge" localwork <<<"$(message "Land local work.")"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "a squash in a repo with no remote"
}

unprimed_repo() {
  local d
  d="$(mktemp -d "$WORK/repo.XXXXXX")"
  git -C "$d" init -q -b main
  printf '[user]\n\temail = bin-stubs@example.com\n\tname = bin-stubs\n' >>"$d/.git/config"
  mkdir -p "$d/.claude/rules" "$d/bin"
  printf '*.log\n' >"$d/.gitignore"
  printf '# Notes\n' >"$d/notes.md"
  printf '# Own\n\nA rule this repo wrote before bin-stubs arrived.\n' >"$d/.claude/rules/own.md"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo deployed' >"$d/bin/deploy"
  chmod +x "$d/bin/deploy"
  git -C "$d" add -A
  git -C "$d" commit -q -m "before bin-stubs"
  printf '%s\n' "$d"
}

test_first_landing() {
  say "a repo's first commit of bin-stubs's files lands on main through bin/commit, bin/merge and bin/cleanup"
  local repo origin="$WORK/landing-origin.git" base
  FAKE_CLAUDE="$WORK/fake-claude"
  CLAUDE_LOG="$WORK/claude.log"
  fake_claude "$FAKE_CLAUDE"
  repo="$(unprimed_repo)"
  keep "$repo"
  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main
  base="$(git -C "$repo" rev-parse HEAD)"

  git -C "$repo" switch -q -c prime
  mv "$repo/.claude/rules/own.md" "$WORK/own.md"
  prime_repo "$repo" shell
  printf '%s\n' "$REPO_IGNORE" >>"$repo/.gitignore"
  mkdir -p "$repo/test/bin"
  cat >"$repo/test/bin/deploy_test.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ "$("$(dirname "${BASH_SOURCE[0]}")/../../bin/deploy")" = deployed ]
EOF
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/test/run"
  chmod +x "$repo/test/bin/deploy_test.sh" "$repo/test/run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)") $(row_of root "$(summary)")" "PASS PASS" "the gate's first run in the repo"
  commit -- --no-push prime
  assert_rc 0 "the first commit of bin-stubs's files, on a branch at the repo root"
  [ ! -s "$CLAUDE_LOG" ] || die "the first commit sent a rule from bin-stubs to the reviewer: $(sessions)"
  assert_eq "$(git -C "$repo" config --get core.hooksPath)" ".githooks" "the hooks path the first commit set"
  mv "$WORK/own.md" "$repo/.claude/rules/own.md"
  commit -- --no-push prime
  assert_rc 0 "the commit that brings back the repo's own rule"
  assert_eq "$(sessions)" "audit " "the review of the repo's own rule"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "the commits left the root dirty: $(git -C "$repo" status --porcelain)"

  : >"$CLAUDE_LOG"
  run_log env PATH="$FAKE_CLAUDE:$PATH" FAKE_CLAUDE_LOG="$CLAUDE_LOG" "$repo/bin/merge" prime <<<"$(message "Use bin-stubs.")"
  assert_rc 0 "bin/merge of the branch that brought bin-stubs's files, started with the root on that branch"
  [ ! -s "$CLAUDE_LOG" ] || die "the landing reviewed a rule again: $(sessions)"
  assert_eq "$(git -C "$repo" branch --show-current)" "main" "the branch the root is on after the landing"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$repo" log -1 --format=%s)" "Use bin-stubs." "the landing's message"
  assert_eq "$(git -C "$repo" rev-parse 'HEAD^{tree}')" "$(git -C "$repo" rev-parse 'prime^{tree}')" "the landing's tree"
  assert_eq "$(git -C "$origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "the landing left the root dirty: $(git -C "$repo" status --porcelain)"
  grep -qE '^<!-- audited: [0-9a-f]{12} -->$' <<<"$(tail -n 1 "$repo/.claude/rules/own.md")" || die "main holds the repo's own rule unreviewed"
  assert_eq "$("$repo/bin/deploy")" "deployed" "the repo's own script after the landing"

  expect_ok "$repo/bin/cleanup" prime
  grep -qxF "bin/cleanup: removed prime" "${LAST_LOG}" || die "bin/cleanup kept the landed branch"
  expect_ok "$repo/bin/ci"
  expect_ok "$repo/bin/start" next
  [ -x "$repo/.worktrees/next/bin/ci" ] || die "the first branch after the landing holds no bin/ci"
}

run_tests test_merge test_first_landing
