#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load seeds

test_own_venv() {
  say "a Python app that installs itself gets a .venv of its own in a new worktree and in bin/tune's copy"
  local repo wt
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  seed_python "$repo"
  mkdir -p "$repo/src/app" "$repo/tests/app"
  : >"$repo/src/app/__init__.py"
  mv "$repo/src/add.py" "$repo/src/app/add.py"
  mv "$repo/tests/test_add.py" "$repo/tests/app/test_add.py"
  printf 'from app.add import add\n\n\ndef test_add() -> None:\n    assert add(1, 2) == 3\n' >"$repo/tests/app/test_add.py"
  grep -v pythonpath "$repo/pyproject.toml" >"$WORK/pyproject.toml"
  printf '\n[build-system]\nrequires = ["uv_build>=0.5"]\nbuild-backend = "uv_build"\n' >>"$WORK/pyproject.toml"
  cp "$WORK/pyproject.toml" "$repo/pyproject.toml"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m app
  expect_ok "$repo/bin/ci"

  expect_ok "$repo/bin/start" feature
  wt="$repo/.worktrees/feature"
  [ -d "$wt/.venv" ] && [ ! -L "$wt/.venv" ] || die "the worktree of an app that installs itself shares main's .venv"
  printf 'def add(a: int, b: int) -> int:\n    return a - b\n' >"$wt/src/app/add.py"
  expect_fail "$wt/bin/test" --all
  grep -q "assert -1 == 3" "${LAST_LOG}" || die "the worktree's tests did not run the worktree's own source: $(cat "${LAST_LOG}")"
  expect_ok "$repo/bin/test" --all

  mkdir -p "$WORK/copy"
  cp -R "$repo/." "$WORK/copy"
  run_log env APP_DIR="$WORK/copy" "$repo/bin/_python/build"
  assert_rc 1 "the build in a copy that still holds main's install"
  (
    # shellcheck source=../../bin/lib/apps.sh
    . "$BIN_STUBS/bin/lib/apps.sh"
    own_venvs "$WORK/copy" "$repo/bin"
  )
  expect_ok env APP_DIR="$WORK/copy" "$repo/bin/_python/build"

  rm -rf "$WORK/copy/.venv"
  ln -s "$repo/.venv" "$WORK/copy/.venv"
  rm "$WORK/copy/uv.lock"
  run_log env APP_DIR="$WORK/copy" "$repo/bin/_python/dependencies" --locked
  assert_rc 1 "bin/dependencies --locked with no lockfile"
  assert_eq "$(readlink "$WORK/copy/.venv")" "$repo/.venv" "the shared .venv after an install that failed"
}

run_tests test_own_venv
