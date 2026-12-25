#!/usr/bin/env bash

root_language() {
  assert_eq "$(app_language "$repo" || echo none)" "$1" "the root's language, $2"
}

test_settings_root() {
  say "a root manifest that only holds settings is not an app"
  local repo
  # shellcheck source=../../bin/lib/apps.sh
  . "$HERE/../bin/lib/apps.sh"
  repo="$(new_repo)"
  keep "$repo"
  survey_put "$repo" package.json pyproject.toml eslint.config.js vitest.setup.ts gulpfile.js conftest.py .github/scripts/x.js
  root_language python "with no other app"
  survey_put "$repo" api/pyproject.toml api/src/add.py web/package.json web/src/index.ts docs/notes.md
  root_language none "beside two apps and with settings alone"
  is_app_dir "$repo" && die "a root that only holds settings counts as an app"
  survey_put "$repo" src/index.js
  root_language javascript "with JavaScript of its own beside a settings-only pyproject.toml"
  rm -r "$repo/src"
  survey_put "$repo" packages/ui/src/index.ts
  root_language javascript "with code in a folder that is no app"
  rm -r "$repo/packages"
  survey_put "$repo" server.js
  root_language javascript "with a script of its own beside its settings"
  rm "$repo/server.js"
  survey_put "$repo" main.py
  root_language python "with a script of its own"
  rm "$repo/main.py"
  survey_put "$repo" build/made.py
  printf 'build/\n' >>"$repo/.gitignore"
  root_language none "with only a file git ignores"
  survey_put "$repo" test/run
  chmod +x "$repo/test/run"
  root_language shell "with settings and a test/run"
}

test_settings_root_ci() {
  say "bin/ci runs the apps beside a root that only holds settings, and the survey says so"
  local repo
  survey_stubs
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  printf '[tool.ruff]\nline-length = 100\n' >"$repo/pyproject.toml"
  mkdir -p "$repo/tool/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/tool/test/run"
  chmod +x "$repo/tool/test/run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of tool "$(summary)")" "PASS" "the app beside a root that only holds settings"
  grep -q "^  root " "${LAST_LOG}" && die "bin/ci ran a root that only holds settings"
  : >"$repo/poetry.lock"
  survey "$repo"
  assert_eq "$(survey_part apps)" "tool: shell" "the apps beside a root that only holds settings"
  assert_eq "$(survey_part "manifests bin/ci would not run")" \
    "pyproject.toml: holds settings and packages for the apps below it, and is not an app itself" "the root's manifest"
  assert_eq "$(survey_part "files an app's scripts do not use")" \
    "stop root: poetry.lock: a package manager the python scripts do not use" "the root's lockfile"
}

test_cargo_workspace() {
  say "a Cargo workspace is read past its comments and dotted keys"
  local dir crate
  # shellcheck source=../../bin/lib/apps.sh
  . "$HERE/../bin/lib/apps.sh"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  for crate in one two dotted named multi was; do
    mkdir "$dir/$crate"
    printf '[package]\nname = "%s"\n' "$crate" >"$dir/$crate/Cargo.toml"
  done
  printf '%s\n' '[workspace] # every crate' 'members = [' '  "one", # the [first] one' '  "two",' '  # "was",' ']' \
    'dependencies.dotted.path = "dotted"' >"$dir/Cargo.toml"
  printf '%s\n' 'dependencies.dotted.workspace = true' 'dependencies.named = { version = "1", path = "../named" }' \
    '# was = { path = "../was" }' '[package]' 'name = "two"' 'description = """' '[workspace]' 'path = "../was"' '"""' \
    '[dependencies.multi] # near' 'path = "../multi"' >"$dir/two/Cargo.toml"
  for crate in one two dotted named multi; do
    is_app_dir "$dir/$crate" && die "a crate of a commented Cargo workspace counts as its own app: $crate"
  done
  is_app_dir "$dir/was" || die "a crate only a comment or a description names is not an app"
  printf '%s\n' 'workspace.members = ["one"] # "two"' 'package.name = "root"' 'dependencies.two.path = "two"' \
    'workspace.exclude = ["named"]' >"$dir/Cargo.toml"
  for crate in one two multi; do
    is_app_dir "$dir/$crate" && die "a crate of a Cargo workspace with dotted keys counts as its own app: $crate"
  done
  is_app_dir "$dir/named" || die "a crate a dotted key excludes is not an app"
  (cd "$dir" && PATH="/usr/bin:/bin" workspace_member one) || die "the workspace check needs more than perl"
}

home_of() {
  (
    # shellcheck source=../../bin/lib/workspace.sh
    . "$HERE/../bin/lib/workspace.sh"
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
    . "$HERE/../bin/lib/workspace.sh"
    unset FLOW_INSTALLS
    install_once same count_install 0
    install_once same count_install 0
    assert_eq "$(wc -l <"$WORK/installs" | tr -d ' ')" 2 "installs with no shared folder"
    FLOW_INSTALLS="$WORK/shared"
    mkdir "$FLOW_INSTALLS"
    install_once same count_install 0
    install_once same count_install 0
    assert_eq "$(wc -l <"$WORK/installs" | tr -d ' ')" 3 "installs with one shared folder"
    recorded "$WORK/other.rc" install_once broken count_install 3 &
    pid=$!
    install_once broken count_install 3 2>/dev/null || rc=$?
    assert_eq "$rc" 3 "one app's result of a shared install that failed"
    rc=0
    job_passed "$WORK/other.rc" "$pid" || rc=$?
    assert_eq "$rc" 3 "the other app's result of a shared install that failed"
    assert_eq "$(wc -l <"$WORK/installs" | tr -d ' ')" 4 "installs after one that failed"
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
  seed_svelte "$repo/ui"
  jq '{name: "top", private, packageManager, overrides, workspaces: ["api", "web", "ui"]}' \
    "$repo/api/package.json" >"$repo/package.json"
  for app in api web ui; do
    jq --arg name "$app" '.name = $name | del(.packageManager, .overrides)' "$repo/$app/package.json" >"$WORK/member.json"
    cp "$WORK/member.json" "$repo/$app/package.json"
    mv "$repo/$app/.nvmrc" "$repo/.nvmrc"
  done
  expect_ok "$repo/bin/dependencies"
  assert_eq "$(grep -c 'audited' "${LAST_LOG}")" 1 "npm installs in one workspace"
  [ -f "$repo/package-lock.json" ] || die "the workspace has no lockfile"
  for app in api web ui; do
    [ ! -e "$repo/$app/package-lock.json" ] || die "$app in a workspace got a lockfile of its own"
  done
  printf '{ "lockfileVersion": 3, "packages": {} }\n' >"$repo/api/package-lock.json"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_rows PASS api web ui
  expect_ok "$repo/bin/ci"
  assert_rows SKIP api web ui

  printf '\nexport const spare = (a: number): number => a;\n' >>"$repo/web/src/add.ts"
  expect_fail "$repo/bin/ci"
  assert_rows FAIL web
  assert_rows PASS api ui
  mv "$repo/node_modules/.package-lock.json" "$WORK/installed.json"
  for app in api web ui; do
    expect_fail "$repo/bin/build" "$app"
    grep -q "node_modules does not match package-lock.json" "${LAST_LOG}" ||
      die "$app built with a workspace install that does not match the lockfile"
  done
}

uv_lock_from() {
  (
    cd "$1"
    # shellcheck source=../../bin/lib/tree-sentinel.sh
    . "$BIN_STUBS/bin/lib/tree-sentinel.sh"
    uv_lock_of
  )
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
  awk '/^dev = / { sub(/^dev = \[/, "checks = [\"idna\", ") } /^default-groups/ { sub(/dev/, "checks") } { print }' \
    "$repo/core/pyproject.toml" >"$WORK/member.toml"
  cp "$WORK/member.toml" "$repo/core/pyproject.toml"
  printf '[tool.uv.workspace]\nmembers = ["api", "core"]\n' >"$repo/pyproject.toml"
  expect_ok "$repo/bin/dependencies"
  compgen -G "$repo/.venv/lib/python*/site-packages/idna" >/dev/null || die "a member's own default group was not installed"
  printf 'version = 1\n' >"$repo/api/uv.lock"
  assert_eq "$(uv_lock_from "$repo/api")" "$(cd "$repo" && pwd -P)/uv.lock" "the lockfile of a member that kept an old one"
  rm "$repo/api/uv.lock"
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
