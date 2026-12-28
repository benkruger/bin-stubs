#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load guards seeds

test_start_branch() {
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
  grep -qxF "bin/start: next, run 'cd .worktrees/feature' on its own and make every edit and run every script there" <<<"$(tail -n 1 "${LAST_LOG}")" ||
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

run_tests test_start_branch
