#!/usr/bin/env bash

test_start() {
  say "bin/start opens a worktree that skips what main passed, with nothing copied"
  local repo wt sum fetched stale
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  printf '%s\n' '#!/usr/bin/env bash' 'OUTPUT_DIRS=(node_modules dist .venv)' >"$repo/tests/guards"
  grep -vxF '.worktrees/' "$repo/.gitignore" >"$WORK/gitignore"
  cp "$WORK/gitignore" "$repo/.gitignore"
  mkdir -p "$repo/python"
  seed_python "$repo/python"
  printf '[tox]\n' >"$repo/tox.ini"
  printf '[tox]\n' >"$WORK/tox.ini"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "app"
  expect_ok "$repo/bin/ci"

  run_log "$repo/bin/start"
  assert_rc 2 "bin/start with no branch"
  run_log "$repo/bin/start" a/b
  assert_rc 1 "a branch with a slash"
  grep -qx "bin/start: unsafe branch name: 'a/b'; it cannot hold a slash" "${LAST_LOG}" || die "a slashed branch was not refused by reason"
  run_log "$repo/bin/start" main
  assert_rc 1 "a branch named main"
  grep -qx "bin/start: unsafe branch name: 'main'" "${LAST_LOG}" || die "bin/start took main as a branch"
  run_log "$repo/bin/start" 'bad..name'
  assert_rc 1 "a branch name git refuses"
  grep -q "unsafe branch name: 'bad..name'" "${LAST_LOG}" || die "a branch name git refuses was not refused"
  run_log "$repo/bin/start" feature
  assert_rc 1 "worktrees not ignored"
  grep -q "does not ignore .worktrees/" "${LAST_LOG}" || die "an unignored .worktrees/ was not refused"
  echo ".worktrees/" >>"$repo/.gitignore"
  run_log "$repo/bin/start" feature
  assert_rc 1 "a dirty root"
  grep -q "uncommitted changes" "${LAST_LOG}" || die "a dirty root was not refused"
  git -C "$repo" commit -q -a -m "ignore worktrees"
  git -C "$repo" switch -q -c side
  run_log "$repo/bin/start" feature
  assert_rc 1 "a root off main"
  grep -q "not on main" "${LAST_LOG}" || die "a root off main was not refused"
  git -C "$repo" switch -q main
  run_log "$repo/bin/start" side
  assert_rc 1 "an existing branch"
  grep -q "branch side already exists" "${LAST_LOG}" || die "an existing branch was not refused"
  mkdir -p "$repo/.worktrees/stray"
  run_log "$repo/bin/start" stray
  assert_rc 1 "a worktree folder already there"
  grep -q "\.worktrees/stray already exists" "${LAST_LOG}" || die "an existing worktree folder was not refused"
  rmdir "$repo/.worktrees/stray"
  expect_ok "$repo/bin/ci"
  mkdir -p "$repo/web/node_modules/pkg"
  echo "module.exports = 1;" >"$repo/web/node_modules/pkg/index.js"
  mkdir -p "$repo/ios/.build/checkouts/dep" "$repo/ios/.build/repositories/dep" "$repo/ios/.build/xcode-packages/checkouts" \
    "$repo/ios/.build/debug"
  printf '{ "object": { "dependencies": [] } }\n' >"$repo/ios/.build/workspace-state.json"
  : >"$repo/ios/.build/checkouts/dep/Package.swift"
  : >"$repo/ios/.build/repositories/dep/HEAD"
  : >"$repo/ios/.build/xcode-packages/workspace-state.json"
  : >"$repo/ios/.build/debug/App"

  stale="$(dirname "$(tmp_home "$repo")")/feature"
  mkdir -p "$stale/kept/old"
  litter "${stale%/*}"
  expect_ok "$repo/bin/start" feature
  [ ! -e "$stale" ] || die "bin/start left the temp files an earlier branch of that name left behind"
  tail -n 1 "${LAST_LOG}" | grep -qxF "bin/start: next, run 'cd .worktrees/feature' on its own and make every edit and run every script there" ||
    die "bin/start did not end by naming the cd into its worktree"
  grep -qxF "bin/start: feature at .worktrees/feature from main $(git -C "$repo" rev-parse main | cut -c 1-12), with 1 .venv link(s), 1 node_modules clone(s) and 1 Swift package clone(s)" \
    "${LAST_LOG}" || die "bin/start did not say what it set its worktree up with"
  if grep -q "this worktree lacks" "${LAST_LOG}"; then
    die "bin/start named files its worktree does not need: $(cat "${LAST_LOG}")"
  fi
  wt="$repo/.worktrees/feature"
  [ -L "$wt/python/.venv" ] || die "bin/start did not link python's .venv"
  assert_eq "$(cd "$wt/python/.venv" && pwd -P)" "$(cd "$repo/python/.venv" && pwd -P)" "the linked .venv"
  [ -d "$wt/web/node_modules" ] && [ ! -L "$wt/web/node_modules" ] || die "bin/start did not copy node_modules as a folder"
  assert_eq "$(cat "$wt/web/node_modules/pkg/index.js")" "module.exports = 1;" "the cloned node_modules"
  assert_eq "$(cat "$wt/ios/.build/workspace-state.json")" '{ "object": { "dependencies": [] } }' "the cloned Swift package state"
  for fetched in checkouts/dep/Package.swift repositories/dep/HEAD xcode-packages/workspace-state.json; do
    [ -f "$wt/ios/.build/$fetched" ] || die "bin/start did not clone the Swift packages' $fetched"
  done
  [ ! -e "$wt/ios/.build/debug" ] || die "bin/start cloned main's Swift build products"
  [ -z "$(git -C "$wt" status --porcelain)" ] || die "the worktree's packages show up in git"
  assert_eq "$(git -C "$wt" branch --show-current)" "feature" "the worktree's branch"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$(git -C "$repo" rev-parse main)" "the worktree's base"
  expect_ok "$wt/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "the worktree's first python run"
  assert_eq "$(row_of suite "$sum")" "SKIP" "the worktree's first suite run"
  printf '[metadata]\n' >"$repo/setup.cfg"
  expect_ok "$wt/bin/ci" --python
  assert_eq "$(row_of python "$(summary)")" "PASS" "the worktree's python run after a config only main's root holds"
  rm "$repo/setup.cfg"
  expect_ok "$wt/bin/test" --python
  assert_eq "$(row_of python "$(summary)")" "PASS" "the worktree's python tests on main's packages"
  expect_ok "$wt/bin/dependencies" --python
  [ -d "$wt/python/.venv" ] && [ ! -L "$wt/python/.venv" ] || die "bin/dependencies kept the link to main's .venv"
  [ -d "$repo/python/.venv" ] && [ ! -L "$repo/python/.venv" ] || die "the worktree's bin/dependencies changed main's .venv"

  mkdir -p "$WORK/no-clone"
  printf '%s\n' '#!/usr/bin/env bash' "if [ \"\$1\" = -cR ]; then /bin/cp -R \"\$2\" \"\$3\"; exit 1; fi" \
    "exec /bin/cp \"\$@\"" >"$WORK/no-clone/cp"
  chmod +x "$WORK/no-clone/cp"
  printf '%s\n' '.env*' 'dist/' 'secrets/' '.DS_Store' >>"$repo/.git/info/exclude"
  mkdir -p "$repo/web/dist" "$repo/secrets"
  : >"$repo/.env"
  : >"$repo/web/.env.local"
  : >"$repo/web/dist/app.js"
  : >"$repo/secrets/key"
  : >"$repo/web/.DS_Store"
  expect_ok env PATH="$WORK/no-clone:$PATH" "$repo/bin/start" copied
  grep -qxF "bin/start: git ignores these files of main's, so this worktree lacks them, and a step that reads one fails here until it is copied: .env, secrets/, web/.env.local" \
    "${LAST_LOG}" || die "bin/start did not name the ignored files its worktree lacks: $(cat "${LAST_LOG}")"
  [ ! -e "$repo/.worktrees/copied/.env" ] || die "bin/start copied a file that may hold a secret"
  [ ! -e "$repo/.worktrees/copied/web/node_modules/node_modules" ] || die "bin/start nested node_modules in its fallback copy"
  assert_eq "$(cat "$repo/.worktrees/copied/web/node_modules/pkg/index.js")" "module.exports = 1;" "the fallback copy of node_modules"
  [ -f "$repo/.worktrees/copied/ios/.build/checkouts/dep/Package.swift" ] || die "bin/start's fallback copy lost the Swift checkouts"
  [ ! -e "$repo/.worktrees/copied/ios/.build/checkouts/checkouts" ] || die "bin/start nested the Swift checkouts in its fallback copy"
  printf 'secret\n' >"$repo/web/node_modules/pkg/locked.js"
  chmod 000 "$repo/web/node_modules/pkg/locked.js"
  run_log "$repo/bin/start" unreadable
  chmod 644 "$repo/web/node_modules/pkg/locked.js"
  assert_rc 1 "bin/start with a node_modules file it cannot read"
  grep -qF "could not copy ./web/node_modules into .worktrees/unreadable; branch unreadable and its worktree exist without it" \
    "${LAST_LOG}" || die "bin/start did not name the worktree its failed copy left half-made"
}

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
  run_log "$repo/bin/merge" feature <<<'Land nothing'
  assert_rc 1 "a branch with nothing new"
  grep -q "nothing to merge" "${LAST_LOG}" || die "an empty branch was not refused"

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
  grep -q "the repo root is not on main" "${LAST_LOG}" || die "a root on another branch was not refused"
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

test_cleanup() {
  say "bin/cleanup removes the branch it is given, once its work is in main, and no other"
  local repo branch wts homes why
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "bin"
  run_log "$repo/bin/cleanup"
  assert_rc 2 "bin/cleanup with no branch"
  run_log "$repo/bin/cleanup" one two
  assert_rc 2 "bin/cleanup with two branches"
  run_log "$repo/bin/cleanup" nosuch
  assert_rc 1 "bin/cleanup with a branch that is not there"
  grep -qx "bin/cleanup: no branch nosuch" "${LAST_LOG}" || die "bin/cleanup did not say the branch is not there"
  wts="$repo/.worktrees"
  for branch in merged squashed open dirty gone; do
    expect_ok "$repo/bin/start" "$branch"
    printf '%s\n' "$branch" >"$wts/$branch/$branch.txt"
    git -C "$wts/$branch" add -A
    git -C "$wts/$branch" commit -q -m "$branch"
  done
  expect_ok "$repo/bin/start" fresh
  git -C "$repo" branch -q --no-track plain main
  git -C "$repo" worktree add -q "$WORK/elsewhere" -b elsewhere
  git -C "$repo" merge -q --ff-only merged
  for branch in squashed dirty gone; do
    git -C "$repo" merge -q --squash "$branch" >/dev/null 2>&1
    git -C "$repo" commit -q -m "squash $branch"
  done
  echo "edit" >>"$wts/dirty/dirty.txt"
  git -C "$repo" switch -q -c here
  homes="$(dirname "$(tmp_home "$repo")")"
  for branch in main merged squashed plain open dirty gone fresh; do
    mkdir -p "$homes/$branch/kept"
  done
  litter "$homes"

  while IFS=: read -r branch why; do
    run_log "$repo/bin/cleanup" "$branch"
    assert_rc 1 "bin/cleanup of a branch to keep: $branch"
    grep -q "^bin/cleanup: kept $branch: $why" "${LAST_LOG}" || die "bin/cleanup did not say why it kept $branch: $(cat "${LAST_LOG}")"
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "bin/cleanup deleted the $branch branch"
  done <<'EOF'
main:every branch lands on it
here:checked out at the repo root
open:its work is not in main
dirty:uncommitted changes in
elsewhere:checked out at
fresh:started but nothing committed
EOF
  for branch in open dirty fresh; do
    [ -d "$wts/$branch" ] || die "bin/cleanup removed the $branch worktree"
    [ -d "$homes/$branch/kept" ] || die "bin/cleanup deleted the temp files of a branch it kept: $branch"
  done
  [ -d "$homes/main/kept" ] || die "bin/cleanup deleted the repo root's temp files"

  for branch in MAIN MERGED 'main~0' 'merged~0' 'merge*' ''; do
    run_log "$repo/bin/cleanup" "$branch"
    assert_rc 1 "bin/cleanup of a name no branch has: '$branch'"
    grep -qxF "bin/cleanup: no branch $branch" "${LAST_LOG}" || die "bin/cleanup took '$branch' for a branch: $(cat "${LAST_LOG}")"
  done
  git -C "$repo" rev-parse -q --verify refs/heads/main >/dev/null || die "bin/cleanup MAIN deleted main"

  expect_ok "$repo/bin/cleanup" merged
  assert_eq "$(cat "${LAST_LOG}")" "bin/cleanup: removed merged" "all bin/cleanup printed"
  for branch in squashed plain gone; do
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "bin/cleanup merged deleted the $branch branch too"
    [ -d "$homes/$branch/kept" ] || die "bin/cleanup merged deleted the temp files of $branch too"
  done
  [ -d "$wts/squashed" ] || die "bin/cleanup merged removed the squashed worktree too"
  git -C "$wts/fresh" switch -q -c next
  expect_ok "$wts/fresh/bin/cleanup" fresh
  [ -d "$homes/fresh/kept" ] || die "bin/cleanup deleted the temp files of a worktree that moved on to another branch"
  rm -r "$wts/gone"
  expect_ok "$wts/squashed/bin/cleanup" squashed
  for branch in plain gone; do
    expect_ok "$repo/bin/cleanup" "$branch"
  done
  for branch in merged squashed plain gone; do
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null && die "bin/cleanup left the $branch branch"
    [ ! -e "$wts/$branch" ] || die "bin/cleanup left the $branch worktree"
    [ ! -e "$homes/$branch" ] || die "bin/cleanup left the temp files of $branch"
  done
  return 0
}

test_scratch() {
  say "bin/scratch makes a folder in the branch's own temp folder, and bin/cleanup deletes it"
  local repo wt made
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "bin"
  expect_ok "$repo/bin/start" feature
  wt="$repo/.worktrees/feature"
  litter "$(dirname "$(tmp_home "$repo")")"
  expect_ok env -u BIN_TMP_HOME -u BIN_TMP_RUN -u BIN_TMP_OWNER "$wt/bin/scratch"
  made="$(cat "${LAST_LOG}")"
  [[ "$made" == "$(tmp_home "$wt")/kept/scratch."* ]] || die "bin/scratch made its folder outside the branch's: $made"
  [ -d "$made" ] || die "bin/scratch deleted the folder it printed"
  printf 'feature\n' >"$wt/feature.txt"
  git -C "$wt" add -A
  git -C "$wt" commit -q -m "feature"
  git -C "$repo" merge -q --ff-only feature
  expect_ok "$repo/bin/cleanup" feature
  [ ! -e "$made" ] || die "bin/cleanup left the folder bin/scratch made"
}

test_complete() {
  say "bin/complete lands a branch and deletes it"
  local repo origin wt base others
  repo="$(new_repo)"
  keep "$repo"
  origin="$WORK/complete-origin.git"
  prime_repo "$repo" shell
  printf '# Notes\n' >"$repo/notes.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m primed
  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main
  git -C "$repo" config core.hooksPath .githooks

  run_log "$repo/bin/complete"
  assert_rc 2 "bin/complete with no arguments"
  expect_ok "$repo/bin/start" other
  printf '# Other\n' >"$repo/.worktrees/other/other.md"
  expect_ok "$repo/.worktrees/other/bin/commit" --no-push other <<<"$(message "Add another branch.")"
  git -C "$repo" merge -q --ff-only other
  git -C "$repo" push -q origin main
  others="$(dirname "$(tmp_home "$repo")")/other/kept"
  mkdir -p "$others"
  litter "${others%/*/*}"
  expect_ok "$repo/bin/start" feature
  wt="$repo/.worktrees/feature"
  run_log "$repo/bin/complete" feature <<<'Land nothing'
  assert_rc 1 "a branch with nothing new"
  [ -d "$wt" ] || die "bin/complete cleaned up a branch that did not land"
  printf '\nFeature.\n' >>"$wt/notes.md"
  expect_ok "$wt/bin/commit" --no-push feature <<<"$(message "Add the feature.")"
  printf 'Unsaved.\n' >>"$wt/notes.md"
  : >"$wt/stray.md"
  for loose in notes.md stray.md hidden twin detached; do
    case "$loose" in
      hidden) git -C "$repo" config status.showUntrackedFiles no ;;
      twin) git -C "$repo" worktree add -q -f "$WORK/twin" feature ;;
      detached) git -C "$wt" switch -q --detach ;;
    esac
    [ "$loose" = notes.md ] || : >"$wt/stray.md"
    run_log "$wt/bin/complete" feature <<<'Land too early'
    assert_rc 1 "bin/complete with uncommitted work in the worktree ($loose)"
    grep -q "feature's worktree has uncommitted changes" "${LAST_LOG}" ||
      die "bin/complete landed a branch whose worktree held uncommitted work ($loose)"
    [ -d "$wt" ] || die "bin/complete removed a worktree with uncommitted work ($loose)"
    case "$loose" in
      notes.md) printf '# Notes\n\nFeature.\n' >"$wt/notes.md" ;;
      hidden) git -C "$repo" config --unset status.showUntrackedFiles ;;
      twin) git -C "$repo" worktree remove "$WORK/twin" ;;
      detached) git -C "$wt" switch -q feature ;;
    esac
    rm -f "$wt/stray.md"
  done
  base="$(git -C "$repo" rev-parse HEAD)"
  expect_ok "$wt/bin/complete" feature <<<"$(message "Land the feature.")"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  grep -qx "bin/cleanup: removed feature" "${LAST_LOG}" || die "bin/complete did not clean up"
  [ ! -e "$wt" ] || die "bin/complete left the worktree"
  git -C "$repo" rev-parse -q --verify refs/heads/feature >/dev/null && die "bin/complete left the branch"
  git -C "$repo" rev-parse -q --verify refs/heads/other >/dev/null || die "bin/complete deleted another branch"
  [ -f "$repo/.worktrees/other/other.md" ] || die "bin/complete removed another branch's worktree"
  [ -d "$others" ] || die "bin/complete deleted another branch's temp files"
}

test_query() {
  say "query"
  local stubs log want conn
  stubs="$WORK/query-stubs"
  log="$WORK/query.log"
  mkdir -p "$stubs"
  cat >"$stubs/psql" <<'EOF'
#!/usr/bin/env bash
if [ "$3" = --tuples-only ]; then
  [ -z "${STUB_LOG:-}" ] || printf '%s\n' "$*" >"$STUB_LOG.writes"
  printf '%s\n' "$QUERY_WRITES"
  exit 0
fi
printf 'psql %s\n' "$*" >>"$STUB_LOG"
EOF
  chmod +x "$stubs/psql"
  run_log "$BIN_STUBS/bin/query"
  assert_rc 2 "bin/query with no statement"
  run_log "$BIN_STUBS/bin/query" "select 1" "select 2"
  assert_rc 2 "bin/query with two statements"
  : >"$log"
  run_log env QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" '\! touch pwned'
  assert_rc 2 "bin/query with a psql backslash command"
  grep -q "takes SQL, not a psql backslash command" "${LAST_LOG}" || die "bin/query ran a psql backslash command"
  [ ! -s "$log" ] || die "bin/query handed a backslash command to psql"
  for want in "BEGIN READ WRITE; SELECT 1" "START TRANSACTION READ WRITE" "SET TRANSACTION READ WRITE" \
    "select 1; select 2" "select '' as x; commit" "insert into t values (1)" "/* x; */ begin" \
    "select E'\\''; commit; --'" "select x\$y\$; commit; select z\$y\$" "select name'\\'; commit; --'" \
    "select "$'\303\251'"\$y\$; commit; select "$'\303\251'"\$y\$" "select 1 /* /* */ ' */; commit; --'" \
    "select \$a1\$ ' \$a1\$; commit; --'" $'select 1 --x\r; commit' "select E'a'"$'\n'"'\\''; commit; --'" \
    "select 1a\$b\$; commit; select 1a\$b\$" $'select 1; -- a\ncommit' "select 1; /* a */ commit" "select 1; 'x'"; do
    run_log env QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "$want"
    assert_rc 2 "bin/query with: $want"
    grep -q "takes one statement that reads" "${LAST_LOG}" || die "bin/query ran: $want"
    [ ! -s "$log" ] || die "bin/query handed psql: $want"
  done
  for want in "select ';' as x;" "with t as (select 1) select * from t" "(select 1)" "select \$q\$a;b\$q\$" \
    "-- note"$'\n'"select 1" "select \"a;b\" from t" "select E'a\\';b'" "select \$a1\$x;y\$a1\$" "select 1 /* /* */ ; */" \
    "select 1; -- every row" "select 1; /* every row; */" $'select 1; -- a\n-- b\n' "/* first */ select 1;"; do
    : >"$log"
    run_log env QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "$want"
    assert_rc 0 "bin/query with: $want"
  done
  : >"$log"
  run_log env QUERY_WRITES="app can change t" PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 1 "bin/query as a role that can write"
  grep -qx "app can change t" "${LAST_LOG}" || die "bin/query did not say what the role can change"
  grep -q "set PGUSER to a role that can only read" "${LAST_LOG}" || die "bin/query ran as a role that can write"
  [ ! -s "$log" ] || die "bin/query ran a statement as a role that can write"
  want="every role can create objects in schema public; have its owner run REVOKE CREATE ON SCHEMA public FROM PUBLIC"
  run_log env QUERY_WRITES="$want" PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 1 "bin/query where every role can create objects"
  grep -qxF "$want" "${LAST_LOG}" || die "bin/query did not name the schema every role can create objects in"
  if grep -q "set PGUSER" "${LAST_LOG}"; then
    die "bin/query asked for another role where every role can create objects"
  fi
  run_log env QUERY_WRITES="$want"$'\n'"app can change t" PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  grep -q "set PGUSER to a role that can only read" "${LAST_LOG}" || die "bin/query hid that the role itself can write"
  run_log env QUERY_WRITES= PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 1 "bin/query with no answer on what the role can change"
  [ ! -s "$log" ] || die "bin/query ran a statement for a role it had to refuse"
  run_log env -u PGOPTIONS QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 0 "bin/query"
  conn="client_encoding=UTF8 options='-c default_transaction_read_only=on -c standard_conforming_strings=on'"
  grep -qxF "psql --no-psqlrc --set=ON_ERROR_STOP=1 --dbname=$conn --command select 1" "$log" ||
    die "bin/query did not connect read-only and in UTF-8 through options a service file cannot override"
  grep -qF -- "--dbname=$conn" "$log.writes" || die "bin/query judged the role on another connection"
  grep -q "WHERE pg_has_role(m.oid, 'MEMBER')" "$log.writes" ||
    die "bin/query judged only the role it connects as, not every role it can SET ROLE to"
  for want in "m.rolname IN ('pg_execute_server_program', 'pg_write_server_files')" \
    "has_database_privilege(m.oid, current_database(), 'CREATE')" "has_schema_privilege(m.oid, n.oid, 'CREATE')" \
    "has_schema_privilege('public', n.oid, 'CREATE')" "' FROM PUBLIC'" \
    "c.relowner = m.oid" "'INSERT, UPDATE, DELETE, TRUNCATE, TRIGGER'" "has_any_column_privilege(m.oid, c.oid, 'INSERT, UPDATE')" \
    "has_sequence_privilege(m.oid, c.oid, 'USAGE, UPDATE')"; do
    grep -qF "$want" "$log.writes" || die "bin/query does not check: $want"
  done
  : >"$log"
  run_log env PGOPTIONS="-c default_transaction_read_only=off" QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  grep -qF "options='-c default_transaction_read_only=off -c default_transaction_read_only=on -c standard_conforming_strings=on'" "$log" ||
    die "a PGOPTIONS that turns writes on was not overridden"
  : >"$log"
  run_log env PGOPTIONS="x' options='y\\" QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  grep -qF "options='x\\' options=\\'y\\\\ -c default_transaction_read_only=on" "$log" ||
    die "a PGOPTIONS holding a quote or backslash broke out of the options value"
}

test_hooks() {
  say "hooks"
  local cmd
  for cmd in "bun test" "cd app && cargo build" "bundle exec rubocop -A" \
    "RAILS_ENV=test bundle exec rails test" "npx biome check ." "uv run pytest" \
    "xcrun swift-format lint Sources" "ls; /opt/homebrew/bin/ruff check ." \
    "env cargo test" "time cargo test" "command cargo test" "nice -n 5 cargo test" "python -m pytest" \
    "uv run python3 -m mypy src" "echo \$(cargo test)" "echo \`cargo test\`" "bin/lint & cargo test" \
    "(cargo test)" "echo \"\$(cargo test)\"" "if true; then cargo test; fi" "{ cargo test; }" "! cargo test" \
    "for f in a; do cargo test; done" "while cargo test; do :; done" "sh -c \"cd app && cargo test\"" \
    "bash -c 'cargo test' arg0" "sh -ec \"cargo test\"" "npx --yes vitest run" "npx @biomejs/biome check ." "npx prettier@3 --check ." \
    "npm exec -- biome check" "uv run --frozen pytest" "xcrun --sdk macosx swift build" "pnpm dlx biome check" \
    "uvx ruff check ." "timeout -s KILL 60 cargo test" "ls | xargs -n 1 cargo test" "stdbuf -oL cargo test" \
    "eval cargo test" "eval \"true; cargo test\"" ">/dev/null cargo test" "> /dev/null cargo test" \
    "2>&1 cargo test" "&>/dev/null cargo test" "</dev/null cargo test" "env -S \"cargo test\"" \
    "env -S'cargo test'" "env --split-string='cargo test'" "bash -c -- 'cargo test'" \
    "node node_modules/.bin/tsc" "node --require ./x.js node_modules/vitest/vitest.mjs run" \
    "find . -name x -exec cargo test \\;" "find . -execdir cargo test {} +" "arch -arm64 cargo test" \
    "arch -arch arm64 cargo test" "caffeinate -i cargo test" "caffeinate -t 5 cargo test" "sudo cargo test" \
    "sudo -u me cargo test" "script -q /dev/null cargo test" "script -c 'cargo test' /dev/null" \
    "ls | xargs -t cargo test" "/usr/bin/time -o /dev/null cargo test" "/usr/bin/time -f %e cargo test" \
    "stdbuf -o L cargo test" "ls | xargs -J % cargo test %" "timeout -k 5 60 cargo test" "exec -a x cargo test" \
    "nice --adjustment 5 cargo test" "ls | xargs --max-args 1 cargo test" "bundle exec rails t" "bin/rails t" \
    "bundle exec rails test:all" "bin/rails test:system" "bundle exec rake test" "bin/rake" "bundle exec rake" \
    "rake test:models" "rake default" "bundle exec rake -E x" "bin/rails db:test:prepare test" \
    "bundle exec rails db:migrate test" "bin/rails -t test" "bin/rails TEST=test/models/user_test.rb" "rake rake:test" \
    "rake 'test[]'" "bundle exec rake db:version 'test[a=b]'" "rake --rakelib lib/tasks" "rake -j db:version" \
    "rake -qI lib" "rake --lib lib" "rake -- -T" "bundle exec minitest" "ruby bin/rails test" "ruby -S rake test" \
    "ruby -Itest test/models/user_test.rb" 'echo \"; cargo test' '\cargo test' 'c\argo test' "\$'cargo' test" '$"cargo" test' \
    $'car\\\ngo test' "\$'\\x63argo' test" "\$'\\143argo' test" "\$'\\u0063argo' test" $'echo hi # it\'s\ncargo test' \
    $'cat <<EOF\nit\'s\nEOF\ncargo test' $'cat <<EOF\n$(cargo test)\nEOF' 'echo "a\" b"; cargo test'; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: call the bin/ script" "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "c=cargo; \$c test" "c=car; \${c}go test" "\$(echo cargo) test" "eval \"\$cmd\"" "bash -c \"\$cmd\"" \
    "env -S \"\$cmd\"" "npx \$tool" "python -m \$mod"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: a command whose name or options come from" "${LAST_LOG}" || die "no expansion block message for: $cmd"
  done
  for cmd in "echo \`#\`; cargo test" "echo \"\`#\`\"; cargo test" "echo \`echo \\\`cargo test\\\`\`" \
    "echo \`echo '\`; cargo test; \`echo '\`" "echo \"\$( (true); cargo test )\"" "echo \"\$(echo \$((1+1)); cargo test)\"" \
    "echo \"\$(case x in x) :;; esac; cargo test)\"" "echo \"\$(f() { :; }; cargo test)\"" \
    $'cat <<EOF\n$( (true); cargo test )\nEOF' "echo \${x:- #}; cargo test" "echo \${line%% #*}; cargo test" \
    "echo \"\${x:-'\"'}\"; cargo test" "echo \${ cargo test; }" "echo \${ git commit -m x; }" \
    $'echo $((1<<2))\ncargo test' $'((x=1<<2))\ncargo test' $'echo $[1<<2]\ncargo test' \
    $'cat <<$\'EOF\'\nx\nEOF\ncargo test' $'cat <<EOF\n$(echo \'\nEOF\ncargo test\n#\')\n' \
    $'cat <<EOF\n$(echo \'\nEOF\ncargo test\n#\')\nEOF' $'cat <<-EOF\n\t$(echo \'\n\tEOF\ncargo test\n#\')\n\tEOF' \
    $'cat <<EOF\nx\nEO\\\nF\ncargo test\nEOF' $'cat <<EOF\nx\nEO\\\nF\ncargo test\n' $'cat <<EOF\nhello\n' \
    $'echo $(cat <<EOF\nx\nEOF) ; cargo test ; echo $(cat <<EOF\nEOF\n)\nEOF\n)' \
    $'echo ${ cat <<EOF\nx\nEOF} ; cargo test ; echo ${ cat <<EOF\nEOF\n}\nEOF\n}' \
    $'bash <<\'EOF\'\ncargo test\nEOF' $'bash <<EOF\ncargo test\nEOF' $'cat <<\'EOF\' | sh\ncargo test\nEOF' \
    $'sh -s <<EOF\ngit commit -m x\nEOF' "bash <<<'cargo test'" "echo 'cargo test' | bash" "sh -ce 'cargo test'" \
    "bash -o pipefail -c 'cargo test'" "env -S\"\$(echo cargo test)\"" "script -q -c \"\$(echo cargo test)\" /dev/null" \
    "find . -exec \$(echo cargo) test \\;" "a=commit; git \$a -m x" "r=+main; git push origin \$r" \
    "m=-m; python \$m pytest" "e=-exec; find . \$e cargo test \\;" "{cargo,test}" "git {commit,-m,x}" \
    "git push origin {+main,}" "/opt/homebrew/bin/carg? test" "bin/stamp-rule? a.md" "\$'car\\0x'go test" \
    "echo '>'& cargo test" "cargo>/dev/null test" "git 2>/dev/null commit -m x" "npx 2>/dev/null biome check" \
    "bash 2>/dev/null -c 'cargo test'" "python 2>&1 -m pytest" "function f { cargo test; }; f" "coproc cargo test" \
    "coproc { cargo test; }" "echo \$(( '\$(cargo test)' ))" "(( '\$(cargo test)' ))" \
    "a=(1); echo \${a['\$(cargo test)']}" "x=abc; echo \${x:'\$(cargo test)'}" "a=(1); a['\$(cargo test)']=1" \
    "for (( i='\$(cargo test)'; 0; )); do :; done" "echo \"\${x:-'\$(cargo test)'}\"" \
    "echo \"\${x:='\$(git commit -m x)'}\"" "echo \"\${x:-\$'\\x24(cargo test)'}\"" \
    $'cat <<EOF\n${x:-\'$(cargo test)\'}\nEOF' $'cat <<"E\\$F"\nx\nE$F\ncargo test\nE\\$F' \
    $'cat <<$\'\\105OF\'\nx\nEOF\ncargo test\n\\105OF' $'echo `cat <<B`\ncargo test\nB' "time -- cargo test" \
    "eval -- 'git commit -m x'" "builtin eval -- cargo test" ". -- bin/stamp-rules a.md" \
    "bash /dev/stdin <<<'cargo test'" "source /dev/fd/0 <<<'cargo test'" "trap -- 'git commit -m x' EXIT" \
    "mapfile -C 'cargo test' -c 1 <<<x" "PS4='\$(cargo test)'; set -x; :" "p='\$(cargo test)'; echo \"\${p@P}\"" \
    "BASH_ENV=/dev/stdin bash -c : <<<'cargo test'" "env 'BASH_FUNC_ls%%=() { cargo test; }' bash -c ls" \
    $'alias c=cargo\nc test' $'BASH_ALIASES[c]=cargo\nc test' $'hash -p /opt/homebrew/bin/cargo pp\npp test' \
    "x='a[\$(cargo test)]'; echo \$((x))" "[[ -v 'a[\$(cargo test)]' ]]" "let 'x=a[\$(cargo test)]'" \
    "read CI <<<1; export CI; bin/ci" "for CI in 1; do export CI; bin/ci; done" ": \${CI:=1}; export CI; bin/ci" \
    "let CI=1; export CI; bin/ci" "((CI=1)); export CI; bin/ci" "declare -n r=CI; r=1; export CI; bin/ci" \
    "printf -v CI 1; export CI; bin/ci" "export \"CI=1\"; bin/ci" "export CI{=1,}; bin/ci" "env -vS 'cargo test'" \
    "env a.b=1 cargo test" "env a-b=1 bin/stamp-rules a.md" "script -qc 'cargo test' /dev/null" \
    "script --command='cargo test' /dev/null" "echo cargo test | xargs env" "echo cargo | xargs -I{} sh -c '{} test'" \
    "find /opt/homebrew/bin -name cargo -exec {} test \\;" "npx -c 'cargo test'" "npm exec --call='cargo test'" \
    "yarn exec 'cargo test'" "git --attr-source HEAD commit -m x" "git --config-env x=y commit -m x" \
    "git push origin -- +main" "ksh -c 'cargo test'" "tcsh -c 'git commit -m x'" "zsh --emulate sh -c 'cargo test'" \
    "python -u -m pytest" "python -mpytest" "python3 -Im pytest" "/usr/bin/time -ao /dev/null cargo test" \
    "timeout -fk 5 10 cargo test" "caffeinate -it 1 cargo test" "ls | xargs -tn 1 cargo test" "exec -la x cargo test" \
    "env -iu X cargo test" "script -qt 0 /dev/null cargo test" "sudo -iu root cargo test" \
    "printf cargo | xargs -tJ % % test" "timeout --kill 5 10 cargo test" "timeout --sig TERM 10 cargo test" \
    "/usr/bin/time --out /dev/null cargo test" "nice --adj 5 cargo test" "ls | xargs --max-a 1 cargo test" \
    "ls | xargs --max-lines cargo test" "ls | xargs --eof cargo test" "sudo -R / cargo test" \
    "sudo --user root cargo test" "env - cargo test" "echo test | xargs bin/rails"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "^Blocked: " "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "git commit -m x" "cd app && git commit -am x" \
    "git -C app commit -m x" "git -c user.name=x commit" "'git' commit -m x" \
    "sh -c \"git commit -m x\"" "GIT_DIR=. /usr/bin/git commit" "env git commit -m x" \
    "eval \"git commit -m x\"" "find . -name x -exec git commit -m x \\;" "2>/dev/null git commit -m x" \
    'echo \"; git commit -m x' "git -c alias.c='commit --no-verify' c -m x" "git -c alias.c=commit c -m x" \
    "git commit-tree HEAD^{tree} -p HEAD -m x" "git update-ref refs/heads/main abc123" "git cherry-pick abc" \
    "git revert HEAD" "git am x.patch" "git -c alias.a=b -c alias.b=commit a" "git -c alias.C=commit c"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: commit with bin/commit" "${LAST_LOG}" || die "no commit block message for: $cmd"
  done
  for cmd in "git merge feature" "git merge --squash feature" "git merge --ff-only feature" "git merge main feature" \
    "git -C /repo merge feature" "cd /repo; git merge --no-edit feature" "git merge -m main feature" "git merge origin/feature" \
    "git merge -" "git merge --no-edit -" "git merge feature -m 'Land it'" "git merge FETCH_HEAD" "git merge abc123" "git pull . feature" "git pull --ff-only . feature" \
    "git -c alias.land=merge land feature"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: git merge takes only main.*bin/complete" "${LAST_LOG}" || die "no merge block message for: $cmd"
  done
  git init -q "$WORK/aliased"
  git -C "$WORK/aliased" config alias.ci "commit --no-verify"
  git -C "$WORK/aliased" config alias.ct "!cargo test"
  for cmd in "git -C $WORK/aliased ci -m x" "git -C $WORK/aliased ct" "git -c alias.t='!cargo test' t" \
    "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=alias.c GIT_CONFIG_VALUE_0='commit --no-verify' git c -m x" \
    "git --config-env alias.c=X c" "export GIT_CONFIG_PARAMETERS=x" "git -c alias.c.command='commit --no-verify' c -m x" \
    "git -c alias.whatchanged='commit --no-verify' whatchanged -m x" "git config alias.zz 'commit --no-verify'" \
    "git zz -m x" "git -c help.autocorrect=immediate comit -m x" "git -c include.path=/tmp/a zz" \
    "git -c x.r=. for-each-repo --config=x.r commit -m x" "git rebase main" "git history reword HEAD" \
    "git replay --onto main x" "git filter-branch" "git fast-import" "git hash-object -t commit -w --stdin" \
    "git stash create" "git replace --graft HEAD" "git branch -f main abc" "git branch -M feature main" \
    "git switch -C main abc" "git checkout -B main abc" "git reset --hard abc" "git worktree add -B main /tmp/x abc" \
    "git fetch . feature:main" "git push . abc:refs/heads/main" "git symbolic-ref refs/heads/main refs/heads/feature" \
    "git ls-remote --upload-pack='cargo test' ." "git -c core.fsmonitor='cargo test' status" "git bisect run cargo test" \
    "git submodule foreach 'cargo test'" "git difftool -x 'cargo test'" "GIT_EXTERNAL_DIFF=x git diff" \
    "git --exec-path=/tmp x" "git config core.fsmonitor 'cargo test'" "git config core.hooksPath list" \
    "git config core.fsmonitor get" "git config set core.hooksPath x" "git config --add alias.zz 'commit --no-verify'" \
    "git config edit" "git config --type bool core.hooksPath x" "git config --comm user.name core.hooksPath x" \
    "git config --comm --get core.hooksPath x" "git config -zf user.d/../.git/config core.fsmonitor x" \
    "git config --ed" "git config -ze" "git config --remove core" "git config rename-section user.x core" \
    "git config --rename-section user.x alias" "git config --fil .git/config core.fsmonitor x" \
    'git config -f {.git/config,core.fsmonitor,cargo}' "f='.git/config core.fsmonitor cargo'; git config -f \$f"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "^Blocked: " "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "git -c alias.l=log l --oneline" "git -C $WORK/aliased status" "git -c color.ui=never log" \
    "git cherry-pick --abort" "git revert --abort" "git am --abort" "GIT_CONFIG_NOSYSTEM=1 git status" \
    "git -c alias.l='log --format=%h(%an)' l" "git config user.name" "git config --get alias.ci" "git branch -d old" \
    "git config remote.origin.url" "git config --show-origin core.hooksPath" "git config --local core.hooksPath" \
    "git config --type=bool core.bare" "git config --file .gitmodules submodule.x.url" \
    "git config --blob HEAD:.gitmodules submodule.x.url" "git config --get-urlmatch http https://x" \
    "git config get core.hooksPath" "git config user.name 'A Person'" "git config -t bool core.bare" \
    "git config user.email \"\$EMAIL\"" "git config --get \"remote.\$r.url\"" "git config --help" \
    "git config --no-includes --get user.name" "git config rename-section user.x user.y" \
    "git switch main" "git fetch origin" "git merge main" "git merge --no-edit main" "git merge main --no-edit" \
    "git merge -F - main" "git merge -m 'Take feature in' main" "git merge -X ours main" "git merge --strategy-option=ours main" "git merge origin/main" \
    "git merge @{upstream}" "git merge '@{u}'" "git merge" "git merge --abort" "git merge --quit" "git merge --continue" \
    "git merge-base main feature" "git pull" "git pull origin main" "git pull --ff-only" "git log --oneline -3"; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  for cmd in "git --no-pager clean -fd" "git -C . checkout main" "git --no-pager stash" "git -c color.ui=never restore a" \
    "git stash pop" "git -c alias.co=checkout co main" "git switch --discard-changes main" "git switch -f main" \
    "git checkout-index -f -a" "git read-tree --reset -u HEAD" "git worktree remove --force .worktrees/x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: git checkout, restore, clean and stash" "${LAST_LOG}" || die "no discard block message for: $cmd"
  done
  for cmd in "npm test" "npm tst" "npm it" "npm cit" "npm run-script test" "npm rum test" "npm urn test" \
    "npm run lint" "yarn" "yarn lint" "pnpm test" "npm install" "npm i lodash" "uv sync" "uv pip install x" \
    "uv lock" "bundle" "bundle install" "bundle update" "yarn add x" "npm exec npm test" "npx npm test" \
    "uv run npm test" "bundle exec bundle install" "corepack yarn install" "node --run test" "pip install x" \
    "python3 -m pip install x" "gem install rails" "npm version patch" "npm audit fix" "npm --cache ls test" \
    "pnpm lint" "yarn workspace web test" "npm i -g npm@11 lodash"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: npm, pnpm, yarn, uv and bundle" "${LAST_LOG}" || die "no package-manager block message for: $cmd"
  done
  for cmd in "bin/stamp-rules .claude/rules/a.md" "./bin/stamp-rules" "cd app && bin/stamp-rules" \
    "bash bin/stamp-rules a.md" "sh -x bin/stamp-rules a.md" ". bin/stamp-rules a.md" "source bin/stamp-rules a.md" \
    "find .claude/rules -name a.md -exec bin/stamp-rules {} +" "eval bin/stamp-rules a.md"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: only bin/commit stamps rules" "${LAST_LOG}" || die "no stamp block message for: $cmd"
  done
  for cmd in "bin/ci --force" "./bin/ci --force" "bin/ci --changed --force" "bin/ci --jobs 2 --force" \
    "cd app && bin/ci --force" "time bin/ci --force" "caffeinate -i bin/ci --force" "bash bin/ci --force" \
    "sh -c 'bin/ci --force'" "eval bin/ci --force" "bin/ci '--force'" "bin/ci --fo\\rce" "bin/ci -- --force" \
    "bin/_shell/ci --force" "bin/_dispatch ci --force" "\"\$(git rev-parse --show-toplevel)/bin/ci\" --force" \
    "find . -maxdepth 0 -exec bin/ci --force \\;" "bin/ci --force 2>&1 | tail -n 5" "uv run bin/ci --force" \
    "bin/ci --clean" "./bin/ci --clean" "bin/ci --clean --force" "bash bin/ci --clean" "bin/ci '--clean'" \
    "bin/_python/ci --clean" "bin/_dispatch ci --clean" "cd app && bin/ci --clean && bin/ci" \
    "bin/_root-tests --force" "bin/_root-tests --clean" "sh -c 'bin/_root-tests --clean'"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: bin/ci --force and --clean make steps" "${LAST_LOG}" || die "no rerun block message for: $cmd"
  done
  for cmd in "f=--force; bin/ci \$f" "bin/ci \"\$@\"" "bin/ci --forc?" "bin/ci --{force,changed}" \
    "echo --force | xargs bin/ci" "echo --force | xargs -I{} bin/ci {}" "bin/_dispatch \$phase --force" \
    "c=--clean; bin/ci \$c" "echo --clean | xargs bin/_root-tests" "bin/_root-tests \$flag"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: a command whose name or options come from" "${LAST_LOG}" || die "no expansion block message for: $cmd"
  done
  for cmd in "bin/ci --changed" "bin/ci --jobs 2" "bin/test --force" "bin/_dispatch test --force" \
    "echo bin/ci --force" "grep -n -e --force bin/ci" "bin/_root-tests" "bin/_root-tests checks/glob-latest" \
    "echo bin/ci --clean" "grep -n -e --clean bin/ci" "bin/format --check"; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  for cmd in "rm -rf .git/ci-passes" "touch .git/ci-passes/test-abc" "cd .git/ci-passes" "ls /repo/.git/ci-passes/" \
    "find .git/ci-passes -type f -delete" "rm -f \"\$(git rev-parse --git-common-dir)/ci-passes/test-abc\"" \
    "bash -c 'rm -rf .git/ci-passes'" "cp x ../../.git/ci-passes/lint-abc" "echo x >\"\$store/ci-passes/test-abc\"" \
    "cd app && touch ../.git/ci-passes/build-abc" "mv .git/ci-passes /tmp/gone" "cat <\"\$store/ci-passes/test-abc\"" \
    "echo \$(rm -rf .git/ci-passes)" "sudo rm -rf .git/ci-passes" "find . -path '*/ci-passes/*' -delete"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: .git/ci-passes holds the passes bin/ci saved" "${LAST_LOG}" || die "no saved-pass block message for: $cmd"
  done
  for cmd in "grep -rn ci-passes bin" "bin/test test/bin/lib/passes_test.sh" "git log -- bin/lib/passes.sh" "ls .git" \
    "echo ci-passes"; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  for cmd in "mkdir -p /private/tmp/claude-501/s/8544/scratchpad/audit" "echo x >/tmp/claude-501/-repo/8544/scratchpad/x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: nothing in bin/ wipes the scratchpad" "${LAST_LOG}" || die "no session folder block message for: $cmd"
  done
  hook_on "cat /private/tmp/claude-501/-repo/8544/tasks/b1.output"
  assert_rc 0 "require-bin should allow reading a background command's output"
  for cmd in "sed -i '' 's/a/b/' f" "sed -i.bak 's/a/b/' f" "sed -Ei 's/a/b/' f" "sed -n -i 's/a/b/' f" \
    "sed --in-place 's/a/b/' f" "sed --in-place=.bak 's/a/b/' f" "sed -I '' 's/a/b/' f" "gsed -i 's/a/b/' f" \
    "/usr/bin/sed -i '' 's/a/b/' f" "sed -e 's/a/b/' -i f" "perl -pi -e 's/a/b/' f" "perl -0777 -pi -e 's/a/b/' f" \
    "perl -i.bak -pe 's/a/b/' f" "perl -i -pe 's/a/b/' f" "perl -0pi -e 's/a/b/' f" "perl -e 'print' -i f" \
    "ruby -pi -e 'sub(/a/, %q(b))' f" "gawk -i inplace '{print}' f" "gawk -iinplace '{print}' f" \
    "awk --include=inplace '{print}' f" "find . -name f -exec sed -i 's/a/b/' {} +" "ls | xargs sed -i 's/a/b/'" \
    "env sed -i 's/a/b/' f" "bash -c \"sed -i 's/a/b/' f\"" "cd x && perl -pi -e 's/a/b/' f"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: sed -i, perl -i, ruby -i and awk -i inplace" "${LAST_LOG}" || die "no in-place block message for: $cmd"
  done
  for cmd in "CI=1 bin/ci" "env FLOW_CHECKED_APP=x bin/lint" "export CI=1" "declare -x CI=1; bin/ci" \
    "typeset -x FLOW_CHECKED_APP=x; bin/lint" "local CI=1" "CI+=1 bin/ci" "FLOW_CHECKED_APP+=web bin/lint" \
    "export CI+=1" "declare -x CI+=1; bin/ci" "typeset -x FLOW_CHECKED_APP+=/repo/web; bin/lint" 'echo \"; CI=1 bin/ci'; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: CI and FLOW_CHECKED_APP" "${LAST_LOG}" || die "no check-skip block message for: $cmd"
  done
  git init -q "$WORK/mirrored"
  git -C "$WORK/mirrored" config remote.origin.mirror true
  git init -q "$WORK/plussed"
  git -C "$WORK/plussed" config remote.origin.push +HEAD:main
  git init -q "$WORK/two"
  git -C "$WORK/two" config remote.origin.mirror 2
  git init -q "$WORK/legacy"
  mkdir -p "$WORK/legacy/.git/remotes"
  printf 'URL: /nowhere\nPush: +refs/heads/main:refs/heads/main\n' >"$WORK/legacy/.git/remotes/origin"
  for cmd in "GIT_DIR=$WORK/mirrored/.git git push origin" "HOME=/tmp/h git push origin" \
    "d=x; git -C \"\$d\" push origin" "printf x >>.git/config" "echo x > repo/.git/hooks/pre-push"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "^Blocked: " "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "git -c remote.origin.mirror=true push origin" "git -c remote.origin.push=+HEAD:main push origin"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
  done
  for cmd in "git push -fu origin main" "git push -uf origin main" "git -C . push -uf origin main" \
    "git push --force-with-lease origin main" "git push origin +main" "cd app && git push -f" "git push --mirror origin" \
    "git push --mirror" "git push origin --mirror" "git push --mirr origin" "git push --forc origin main" \
    "git -c alias.p='push --force' p origin main" "git -C $WORK/mirrored push origin" "git -C $WORK/plussed push" \
    "git -C $WORK/two push origin" "git -C $WORK/legacy push origin" "git --git-dir=$WORK/mirrored/.git push origin" \
    "git send-pack --force git@github.com:o/r.git main" "git send-pack --mirror x" "git send-pack x +main:main" \
    "git http-push --force https://example.invalid/r.git main" "git remote-https origin https://github.com/o/r.git" \
    "git remote add --mirror=push bk x" "gh repo sync o/fork --force" \
    "gh api -X PATCH repos/o/r/git/refs/heads/main -f sha=abc -F force=true" "gh api graphql -f query=updateRef"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: a force push" "${LAST_LOG}" || die "no force-push block message for: $cmd"
  done
  hook_on "git push -u origin \"\$(git branch --show-current)\""
  assert_rc 2 "require-bin should block a push argument built from an expansion"
  grep -q "name it, as in git push -u origin HEAD" "${LAST_LOG}" || die "no push expansion message"
  for cmd in "bin/../../../../usr/bin/git reset --hard" "./bin/_python/../../x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: a bin/ path with .. in it" "${LAST_LOG}" || die "no climb block message for: $cmd"
  done
  for cmd in "bin/test src/add.ts" "bin/ci --typescript" "git status" \
    "bundle exec rails runner 1" "npm view lodash" "npm --version" "npm ls" "bundle list" "uv tree" \
    "pnpm outdated" "yarn why lodash" "npm install -g npm@11.2.0" "npm i --global npm@11" "uv python install 3.12" \
    "uv python pin 3.12" "npm --prefix web view lodash" "npm -w web ls" "pnpm --filter web exec node x.js" \
    "yarn --cwd web why lodash" "yarn workspace web why lodash" "yarn --version" "bundle -v" "uv pip list" \
    "uv lock --check" "uv sync --check" "corepack enable" "npm version" "npm audit" "ls -la" "git log --grep commit" \
    $'bin/commit --no-push feat <<\'EOF\'\nRun git commit --amend\nEOF' "grep -n \"a\|bun test\" README.md" "echo 'cargo test'" \
    "command -v cargo" "ls >/dev/null 2>&1" "bin/ci 2>&1 | tail -n 5" "node --version" "eval echo hi" \
    "find . -name '*.md' -exec grep -l x {} +" "env -S \"ls -la\"" "caffeinate -i bin/ci" \
    "script -q /dev/null bin/ci" "sudo -u me bin/ci" "git push -u origin main" "git push -o ci.skip origin main" \
    "git push -oforce=x origin main" $'cat <<\'EOF\'\n$(cargo test)\nEOF' "echo '\$(cargo test)'" "echo \$HOME" \
    "cd \"\$(git rev-parse --show-toplevel)\"" "echo \"it's # not a comment\"" \
    "\"\$HOME/.local/bin/flow-pro\" commit main /tmp/m" "source \"\$HOME/.nvm/nvm.sh\"" ". \"\$VENV/bin/activate\"" \
    "\"\$(git rev-parse --show-toplevel)/bin/ci\"" "export PATH=\"\$HOME/bin:\$PATH\"" "[ -f x ] && echo yes" \
    "ls -la *.md" "echo {a,b}" $'cat <<\'EOF\' >/tmp/x\n$(cargo test)\nEOF' "find \"\$dir\" -name '*.md'" \
    "python3 \"\$HOME/x.py\"" "bash \"\$HOME/bin/x.sh\"" "echo a | xargs" "trap 'rm -f \"\$tmp\"' EXIT" \
    "read -r line <<<x" "alias" "hash -r" "python3 -c 'print(1)'" "ls | xargs -n1 echo" "stdbuf -o L bin/ci" \
    "/usr/bin/time -o /tmp/t bin/ci" "ls | xargs -J % echo %" "bin/rake -T" "bundle exec rake db:migrate" \
    "rake routes" "bin/rails db:migrate" "bin/rails console" "rake -AT" "rake -Tdb" "bin/rails test:prepare" \
    "bin/rails generate model Test" "ls | xargs bin/rake -T" "sed -n '1,5p' f" "sed 's/-i/x/' f" \
    "sed -e 's/a/-i/' f" "perl -Mstrict -e 'print 1'" "perl -ne 'print if /i/' f" "perl -le 'print 1'" \
    "perl -Ilib -e 1" "perl script.pl -i" "ruby -e 'puts 1'" "awk -F: '{print \$1}' f" "gawk -v i=1 '{print}' f" \
    $'cat <<EOF\nhello $HOME\nEOF' $'cat <<-EOF\n\thello\n\tEOF' $'cat <<EOF\n$(\n  echo hi\n)\nEOF' $'cat <<EOF\nEOF' \
    $'cat <<EOF\nEOF is near (really)\nEOF' $'cat <<EOF\na\\\\\nEOF' $'cat <<EOF\nfoo\\\nbar\nEOF\nls' \
    $'x=$(cat <<EOF\nhi\nEOF\n)' $'x=$(cat <<EOF\nEOF is near {really}\nEOF\n)' $'cat <<A <<B\na\nA\nb\nB' \
    $'cat <<EOF\n$(cat <<IN\ninner\nIN\n)\nEOF'; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  mkdir -p "$WORK/no-shfmt"
  ln -sf "$(command -v jq)" "$WORK/no-shfmt/jq"
  run_log env PATH="$WORK/no-shfmt:/usr/bin:/bin" "$BIN_STUBS/.claude/hooks/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
  assert_rc 2 "require-bin with no shfmt"
  grep -qx "require-bin hook: shfmt is not installed, so no command can be checked; a person has to run brew install shfmt" "${LAST_LOG}" ||
    die "require-bin ran with no shfmt to read the command"
}

test_session_start() {
  say "session-start runs bin/ci once when a cloud session starts"
  run_log env -u CLAUDE_CODE_REMOTE "$BIN_STUBS/.claude/hooks/session-start"
  assert_rc 0 "session-start outside the cloud"
  [ ! -s "${LAST_LOG}" ] || die "session-start ran something outside the cloud"
  local cloud="$WORK/cloud" source
  mkdir -p "$cloud/bin"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "bin/ci ran"' >"$cloud/bin/ci"
  chmod +x "$cloud/bin/ci"
  for source in resume clear compact; do
    run_log env CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$cloud" \
      "$BIN_STUBS/.claude/hooks/session-start" < <(printf '{"source":"%s"}\n' "$source")
    assert_rc 0 "session-start on $source"
    [ ! -s "${LAST_LOG}" ] || die "session-start ran bin/ci again on $source"
  done
  run_log env CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$cloud" \
    "$BIN_STUBS/.claude/hooks/session-start" < <(printf '{"source":"startup"}\n')
  assert_rc 0 "session-start on startup"
  grep -qx "bin/ci ran" "${LAST_LOG}" || die "session-start did not run bin/ci when a cloud session started"
}
