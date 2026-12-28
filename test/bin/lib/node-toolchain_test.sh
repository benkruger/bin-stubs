#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases seeds

test_node_toolchain_missing() {
  say "the Node toolchain check names a missing Node, npm or lockfile"
  local app="$WORK/node-app" stubs="$WORK/node-tools"
  mkdir -p "$app/node_modules"
  git init -q "$app"
  printf '26\n' >"$app/.nvmrc"
  printf '{ "packageManager": "npm@11.0.0" }\n' >"$app/package.json"
  saying "$stubs/node" 'exit 1'
  saying "$stubs/npm" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: node is not installed; .nvmrc pins 26 (nvm install 26)" "a computer with no Node" \
    toolchain_probe javascript toolchain_check "$app"
  saying "$stubs/node" 'echo v26.1.0'
  PATH="$stubs:$PATH" says "toolchain: npm is not installed; package.json pins npm@11.0.0" "a computer with no npm" \
    toolchain_probe javascript toolchain_check "$app"
  saying "$stubs/npm" 'echo 10.0.0'
  PATH="$stubs:$PATH" says "toolchain: npm 10.0.0 is active but package.json pins 11.0.0; install it with: npm install -g npm@11.0.0" "another npm" \
    toolchain_probe javascript toolchain_check "$app"
  saying "$stubs/npm" 'exit 0'
  PATH="$stubs:$PATH" says "packages: package-lock.json is missing; run bin/dependencies" "an app with no lockfile" \
    toolchain_probe javascript packages_check "$app"
}

language_sections typescript toolchain
run_tests test_node_toolchain_missing
