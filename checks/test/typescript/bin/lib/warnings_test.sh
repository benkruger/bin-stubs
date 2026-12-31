#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate

warned() {
  printf '%b\n' "$1" >"$WORK/warned"
  helper_probe "$WORK" typescript/bin/lib/warnings.sh printed_warning "$WORK/warned"
}

test_node_warnings() {
  say "a line Node or npm warns on is told from any other"
  local line
  for line in '(node:512) Warning: the call is slow' '(node:512) [DEP0040] DeprecationWarning: old' '(node:512) Slow: the call' \
    '# (node:512) Warning: under TAP' '··(node:512) Warning: after dots' 'npm warn old lockfile' 'Warning: a slow page' \
    '(node:512) ExperimentalWarning: new\n(node:512) Warning: slow' '  ..(node:512) [DEP0999] DeprecationWarning: old' \
    '[WebServer] (node:512) [DEP0999] DeprecationWarning: old' '[the api] (node:512) Warning: slow' '[0] (node:512) Warning: slow' \
    '[svelte] state_proxy_equality_mismatch' '\033[33m(node:512) Warning: slow'; do
    expect_ok warned "$line"
  done
  for line in '✔ adds without a DeprecationWarning (0.1ms)' '(node:512) ExperimentalWarning: new' \
    '# (node:512) [X] ExperimentalWarning: new' ''; do
    expect_fail warned "$line"
  done
}

building() {
  jq -n --arg said "$1" '{scripts: {build: "printf \($said | @sh)"}}' >"$WORK/built/package.json"
  helper_probe "$WORK/built" typescript/bin/lib/warnings.sh app_build
}

test_app_build() {
  say "a warning the app's own build prints fails it, and a notice of a large chunk or a slow plugin does not"
  mkdir "$WORK/built"
  expect_ok building '[INFO] mine\n[PLUGIN_TIMINGS] JavaScript callbacks ran for 3.3s\n(!) Some chunks are larger than 500 kB after minification. Consider:\n'
  expect_fail building '\033[33m[INEFFECTIVE_DYNAMIC_IMPORT] src/a.ts is also statically imported\033[39m\n'
  assert_eq "$(tail -n 2 "$LAST_LOG")" "bin/build: the app's build printed a warning; a warning fails the gate:
[INEFFECTIVE_DYNAMIC_IMPORT] src/a.ts is also statically imported" "the warnings an app's build prints"
}

run_tests test_node_warnings test_app_build
