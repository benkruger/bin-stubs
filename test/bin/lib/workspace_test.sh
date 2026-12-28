#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load seeds seeds_node

home_of() {
  (
    # shellcheck source=../../bin/lib/workspace.sh
    . "$BIN_STUBS/bin/lib/workspace.sh"
    workspace_home "$1" "$2"
  )
}

test_workspace_home() {
  say "npm and uv say which folder holds a workspace's packages"
  local repo real
  repo="$(new_repo)"
  keep "$repo"
  real="$(cd "$repo" && pwd -P)"
  mkdir -p "$repo/api" "$repo/web"
  printf '{ "name": "api" }\n' >"$repo/api/package.json"
  printf '{ "name": "web" }\n' >"$repo/web/package.json"
  assert_eq "$(home_of npm "$repo/api")" "$repo/api" "an app with no manifest above it"
  printf '{ "name": "top" }\n' >"$repo/package.json"
  assert_eq "$(home_of npm "$repo/api")" "$repo/api" "an app below a manifest with no workspaces"
  printf '{ "name": "top", "workspaces": ["api"] }\n' >"$repo/package.json"
  assert_eq "$(home_of npm "$repo/api")" "$real" "a member of an npm workspace"
  assert_eq "$(home_of npm "$repo/web")" "$repo/web" "an app the npm workspace does not list"
  assert_eq "$(home_of npm "$repo")" "$repo" "the npm workspace itself"

  printf '[project]\nname = "api"\nversion = "1"\n' >"$repo/api/pyproject.toml"
  printf '[project]\nname = "web"\nversion = "1"\n' >"$repo/web/pyproject.toml"
  printf '[tool.ruff]\nline-length = 100\n' >"$repo/pyproject.toml"
  assert_eq "$(home_of uv "$repo/api")" "$repo/api" "an app below a manifest with no uv workspace"
  printf '[tool.uv.workspace]\nmembers = ["api"]\n' >"$repo/pyproject.toml"
  assert_eq "$(home_of uv "$repo/api")" "$real" "a member of a uv workspace"
  assert_eq "$(home_of uv "$repo/web")" "$repo/web" "an app the uv workspace does not list"
}

count_install() {
  echo ran >>"$WORK/installs"
  return "$1"
}

test_install_once() {
  say "apps that share an install run it once and share its result"
  (
    pid=""
    rc=0
    # shellcheck source=../../bin/lib/workspace.sh
    . "$BIN_STUBS/bin/lib/workspace.sh"
    FLOW_INSTALLS="$WORK/shared"
    mkdir "$FLOW_INSTALLS"
    install_once same count_install 0
    install_once same count_install 0
    assert_eq "$(wc -l <"$WORK/installs" | tr -d ' ')" 1 "installs two apps share"
    recorded "$WORK/other.rc" install_once broken count_install 3 &
    pid=$!
    install_once broken count_install 3 2>/dev/null || rc=$?
    assert_eq "$rc" 3 "one app's result of a shared install that failed"
    rc=0
    job_passed "$WORK/other.rc" "$pid" || rc=$?
    assert_eq "$rc" 3 "the other app's result of a shared install that failed"
    assert_eq "$(wc -l <"$WORK/installs" | tr -d ' ')" 2 "installs after one that failed"
  )
}

assert_rows() {
  local want="$1" app
  shift
  for app in "$@"; do
    assert_eq "$(row_of "$app" "$(summary)")" "$want" "$app in a workspace"
  done
}

test_npm_workspace() {
  say "every app in an npm workspace is installed once at the top and checked on its own"
  local repo app
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  seed_javascript "$repo/api"
  seed_typescript "$repo/web"
  jq '{name: "top", private, packageManager, overrides, workspaces: ["api", "web"]}' \
    "$repo/api/package.json" >"$repo/package.json"
  for app in api web; do
    jq --arg name "$app" '.name = $name | del(.packageManager, .overrides)' "$repo/$app/package.json" >"$WORK/member.json"
    cp "$WORK/member.json" "$repo/$app/package.json"
    mv "$repo/$app/.nvmrc" "$repo/.nvmrc"
  done
  expect_ok "$repo/bin/dependencies"
  assert_eq "$(grep -c 'audited' "${LAST_LOG}")" 1 "npm installs in one workspace"
  [ -f "$repo/package-lock.json" ] || die "the workspace has no lockfile"
  for app in api web; do
    [ ! -e "$repo/$app/package-lock.json" ] || die "$app in a workspace got a lockfile of its own"
  done
  printf '{ "lockfileVersion": 3, "packages": {} }\n' >"$repo/api/package-lock.json"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_rows PASS api web
  expect_ok "$repo/bin/ci"
  assert_rows SKIP api web

  printf '\nexport const spare = (a: number): number => a;\n' >>"$repo/web/src/add.ts"
  expect_fail "$repo/bin/ci"
  assert_rows FAIL web
  assert_rows SKIP api
  mv "$repo/node_modules/.package-lock.json" "$WORK/installed.json"
  for app in api web; do
    expect_fail "$repo/bin/build" "$app"
    grep -q "node_modules does not match package-lock.json" "${LAST_LOG}" ||
      die "$app built with a workspace install that does not match the lockfile"
  done
}

test_uv_workspace() {
  say "every app in a uv workspace is installed once at the top and checked on its own"
  local repo app
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  for app in api core; do
    seed_python "$repo/$app"
    awk -v name="$app" '/^name = / { $0 = "name = \"" name "\"" } { print }' "$repo/$app/pyproject.toml" >"$WORK/member.toml"
    cp "$WORK/member.toml" "$repo/$app/pyproject.toml"
    mv "$repo/$app/.python-version" "$repo/.python-version"
  done
  printf '[tool.uv.workspace]\nmembers = ["api", "core"]\n' >"$repo/pyproject.toml"
  expect_ok "$repo/bin/dependencies"
  assert_eq "$(grep -c '^Resolved ' "${LAST_LOG}")" 1 "uv installs in one workspace"
  for app in api core; do
    [ ! -e "$repo/$app/.venv" ] || die "$app in a workspace got a .venv of its own"
  done
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_rows PASS api core
  expect_ok "$repo/bin/ci"
  assert_rows SKIP api core

  printf '\n\ndef spare() -> int:\n    return 1\n' >>"$repo/core/src/add.py"
  expect_fail "$repo/bin/ci"
  assert_rows FAIL core
  assert_rows SKIP api
  mv "$repo/.venv" "$WORK/venv"
  for app in api core; do
    expect_fail "$repo/bin/build" "$app"
    grep -q ".venv or uv.lock does not match" "${LAST_LOG}" || die "$app built with no workspace install"
  done
}

run_tests test_workspace_home test_install_once test_npm_workspace test_uv_workspace
