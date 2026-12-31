#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

refused() {
  run_log at "$repo" start "$1"
  assert_rc 1 "$3"
  grep -qF "start: $2" "$LAST_LOG" || die "$3 was not refused by reason"
}

test_refusals() {
  say "start refuses a bad name and a root that is not a clean main"
  local repo
  repo="$(new_repo)"
  run_log at "$repo" start
  assert_rc 2 "start with no branch"
  refused a/b "unsafe branch name: 'a/b'; it cannot hold a slash" "a branch with a slash"
  git -C "$repo" switch -q -c side
  refused feature "the repo root is not on main" "a root off main"
  git -C "$repo" switch -q main
  refused side "branch side already exists" "an existing branch"
  git -C "$repo" rm -q .apps
  save "$repo" "no list"
  refused feature "this repo has no .apps" "a repo with none of bin-stubs's scripts"
  : >"$repo/.gitignore"
  refused feature "the repo root has uncommitted changes" "a dirty root"
  save "$repo" "ignore nothing"
  refused feature ".gitignore does not ignore .worktrees/" "a repo that does not ignore its worktrees"
}

packaged_repo() {
  local path
  repo="$(new_repo)"
  printf 'python\n' >"$repo/.apps"
  saying "$repo/python/bin/_own_venv" "echo \"\$0\" >>\"$WORK/own-venvs\""
  save "$repo" app
  mkdir "$repo/python/.venv"
  for path in web/node_modules/pkg/index.js ios/.build/checkouts/dep/Package.swift ios/.build/debug/App; do
    mkdir -p "$repo/${path%/*}"
    echo "$path" >"$repo/$path"
  done
}

test_start() {
  say "start opens a worktree with main's packages, and says what it lacks"
  local repo wt stale
  packaged_repo
  printf '%s\n' '.env*' 'secrets/' '.DS_Store' >>"$repo/.git/info/exclude"
  mkdir -p "$repo/secrets" "$repo/dist"
  : | tee "$repo/.env" "$repo/web/.env.local" "$repo/secrets/key" "$repo/dist/app.js" "$repo/web/.DS_Store"
  mkdir -p "$repo/cache"
  printf 'cache/\n' >>"$repo/.git/info/exclude"
  : >"$repo/cache/CACHEDIR.TAG"
  stale="$(dirname "$(home_of "$repo")")/feature"
  mkdir -p "$stale/kept/old"
  litter "${stale%/*}"
  expect_ok at "$repo/web" start feature
  wt="$repo/.worktrees/feature"
  [ ! -e "$stale" ] || die "start left the temp files an earlier branch of that name left behind"
  assert_eq "$(cat "$LAST_LOG")" "start: feature at .worktrees/feature from main $(git -C "$repo" rev-parse main | cut -c 1-12), with 1 .venv link(s), 1 node_modules clone(s) and 1 Swift package clone(s)
start: git ignores these files of main's, so this worktree lacks them, and a step that reads one fails here until it is copied: .env, secrets/, web/.env.local
start: next, run 'cd .worktrees/feature' on its own and make every edit and run every script there" "what start said"
  assert_eq "$(readlink "$wt/python/.venv")" "$repo/python/.venv" "the linked .venv"
  grep -q "\.worktrees/feature/python/bin/_own_venv$" "$WORK/own-venvs" || die "start did not offer an app a .venv of its own"
  [ ! -L "$wt/web/node_modules" ] || die "start linked node_modules"
  cmp "$repo/web/node_modules/pkg/index.js" "$wt/web/node_modules/pkg/index.js" || die "start lost node_modules"
  [ -f "$wt/ios/.build/checkouts/dep/Package.swift" ] || die "start lost the Swift packages"
  [ ! -e "$wt/ios/.build/debug" ] || die "start cloned main's Swift build products"
  [ -z "$(git -C "$wt" status --porcelain)" ] || die "the worktree's packages show up in git"
  assert_eq "$(git -C "$wt" branch --show-current)" "feature" "the worktree's branch"
}

test_unreadable() {
  say "start names the worktree a failed copy left half-made"
  local repo
  packaged_repo
  chmod 000 "$repo/web/node_modules/pkg/index.js"
  refused feature "could not copy ./web/node_modules into .worktrees/feature; branch feature and its worktree exist without it" \
    "a package it cannot read"
  chmod 644 "$repo/web/node_modules/pkg/index.js"
}

run_tests test_refusals test_start test_unreadable
