#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load dependencies twins

test_python_dependencies() { lang_dependencies python; }

test_python_dependencies_no_install() {
  say "Python's bin/dependencies never lets uv download a Python"
  local stubs="$WORK/no-install" app="$WORK/no-install-app" installs="$WORK/no-install-shared"
  mkdir -p "$stubs" "$installs"
  git init -q "$app"
  cat >"$stubs/uv" <<'EOF'
#!/usr/bin/env bash
printf 'uv %s UV_PYTHON_DOWNLOADS=%s\n' "$*" "${UV_PYTHON_DOWNLOADS:-}"
[ "$1 $2" != "python find" ] || exit 1
EOF
  chmod +x "$stubs/uv"
  printf '3.99\n' >"$app/.python-version"
  run_log env -u CI -u UV_PYTHON_DOWNLOADS HOME="$app" PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  assert_rc 1 "Python dependencies with no Python that matches the pin"
  grep -q "no installed Python matches .python-version (3.99)" "${LAST_LOG}" ||
    die "Python bin/dependencies ran without the pinned Python"
  grep -q "^uv sync" "${LAST_LOG}" && die "Python bin/dependencies synced before checking the pinned Python"
  run_log env CI=1 HOME="$app" PATH="$stubs:$PATH" FLOW_INSTALLS="$installs" APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  assert_rc 0 "Python dependencies in CI with a stand-in uv"
  grep -q "^uv sync .* UV_PYTHON_DOWNLOADS=never$" "${LAST_LOG}" || die "Python bin/dependencies let uv download a Python"
}

test_python_dependencies_once() {
  say "Python's bin/dependencies never re-checks what its update just installed"
  local stubs="$WORK/deps-once" app="$WORK/deps-once-app" calls="$WORK/deps-once-calls" installs="$WORK/deps-once-shared"
  mkdir -p "$stubs" "$installs"
  git init -q "$app"
  calls_stub "$stubs" uv "$calls"
  : >"$calls"
  expect_ok env CI=1 HOME="$app" PATH="$stubs:$PATH" FLOW_INSTALLS="$installs" APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  assert_eq "$(cat "$calls")" $'uv workspace list --paths\nuv sync --upgrade --compile-bytecode' "the tools Python bin/dependencies ran"
}

run_tests test_python_dependencies test_python_dependencies_no_install test_python_dependencies_once
