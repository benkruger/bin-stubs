#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

node_saying() {
  saying "$1/node" "if [ \"\${1:-}\" = --version ]; then" "  echo v$2" '  exit 0' 'fi' "exec \"$(command -v node)\" \"\$@\""
}

section_toolchain() {
  local app script manager want
  committed_app
  printf '1.0.0\n' >"$app/.nvmrc"
  for script in "ci --changed" format lint build test dependencies open qa; do
    read -r -a script <<<"$script"
    CI="" NVM_DIR="$WORK/no-nvm" expect_fail leaf "${script[@]}"
    said "toolchain: " "bin/${script[*]} did not enforce its toolchain pin"
  done
  node_saying "$WORK/nvm/bin" 1.0.0
  printf '%s\n' 'nvm() {' "  [ \"\$*\" = \"use 1.0.0\" ] && PATH=\"$WORK/nvm/bin:\$PATH\"" '}' >"$WORK/nvm/nvm.sh"
  CI="" NVM_DIR="$WORK/nvm" expect_ok leaf build
  wrong_pin .nvmrc
  put_back
  while read -r manager want; do
    npm_set "packageManager=$manager"
    expect_fail leaf ci --force
    said "$want" "ci ran on the package manager $manager"
  done <<'EOF'
npm@1.0.0 but package.json pins 1.0.0
pnpm@10.0.0 package.json pins pnpm@10.0.0; pin npm
EOF
  (cd "$app" && npm pkg delete packageManager)
  expect_fail leaf ci --force
  said "package.json pins no packageManager; pin npm" "ci ran with no package manager pinned"
}

node_pinned() {
  CI="" FLOW_CHECKED_APP="" NVM_DIR="$WORK/nvm-switch" PATH="$WORK/node-first:$PATH" \
    bash -c 'set -euo pipefail; . "$1"; toolchain_check "$2"; printf "active %s\n" "$TOOLCHAIN_VERSION"' _ \
    "$BIN_STUBS/$lang/bin/lib/toolchain.sh" "$app"
}

section_pins() {
  local app pin stubbed="$WORK/node-first:$PATH"
  committed_app
  node_saying "$WORK/node-first" 26.15.1
  mkdir "$WORK/nvm-switch"
  printf 'nvm() { echo "$*" >>"%s"; }\n' "$WORK/nvm-switch/calls" >"$WORK/nvm-switch/nvm.sh"
  for pin in 26 26.15 26.15.1 v26 v26.15.1; do
    printf '%s\n' "$pin" >"$app/.nvmrc"
    expect_ok node_pinned
    said "active 26.15.1" "the toolchain check did not name the Node a pin of $pin runs on"
  done
  [ ! -e "$WORK/nvm-switch/calls" ] || die "$lang asked nvm to switch away from a Node its pin already fits"
  for pin in 2 26.1 25 26.15.10; do
    printf '%s\n' "$pin" >"$app/.nvmrc"
    expect_fail node_pinned
    said "node 26.15.1 is active but .nvmrc pins $pin; install it with: nvm install $pin" "Node 26.15.1 ran on a pin of $pin"
  done
  grep -qxF "use 25" "$WORK/nvm-switch/calls" || die "$lang did not ask nvm for a Node its pin fits"
  printf 'lts/*\n' >"$app/.nvmrc"
  expect_fail node_pinned
  said "toolchain: .nvmrc holds \"lts/*\", not a version; pin Node with: node --version | sed 's/^v//' > .nvmrc"
  printf '26\n' >"$app/.nvmrc"
  CI="" PATH="$stubbed" expect_ok leaf_only lint ci
  node_saying "$WORK/node-first" 26.16.0
  CI="" PATH="$stubbed" expect_ok leaf_only lint ci
  said "gate green" "ci kept a pass saved on another Node"
  CI="" PATH="$stubbed" expect_ok leaf_only lint ci
  [ ! -s "${LAST_LOG}" ] || die "$lang ci ran again with nothing changed"
}

test_toolchain_missing() {
  say "the Node toolchain check names a missing Node or npm"
  local app="$WORK/node-app" stubs="$WORK/node-tools"
  mkdir "$app"
  printf '26\n' >"$app/.nvmrc"
  printf '{ "packageManager": "npm@11.0.0" }\n' >"$app/package.json"
  saying "$stubs/node" 'exit 1'
  saying "$stubs/npm" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: node is not installed; .nvmrc pins 26 (nvm install 26)" "a computer with no Node" \
    toolchain_probe toolchain_check "$app"
  saying "$stubs/node" 'echo v26.1.0'
  PATH="$stubs:$PATH" says "toolchain: npm is not installed; package.json pins npm@11.0.0" "a computer with no npm" \
    toolchain_probe toolchain_check "$app"
  saying "$stubs/npm" 'echo 10.0.0'
  PATH="$stubs:$PATH" says "toolchain: npm 10.0.0 is active but package.json pins 11.0.0; install it with: npm install -g npm@11.0.0" "another npm" \
    toolchain_probe toolchain_check "$app"
}

run_sections toolchain pins
run_tests test_toolchain_missing
