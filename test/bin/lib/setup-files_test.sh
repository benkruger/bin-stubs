#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

vitest_names() {
  (cd "$1" && bash -c 'set -euo pipefail; . "$1"; runner_setup_files' _ "$BIN_STUBS/bin/lib/setup-files.sh")
}

test_setup_files() {
  say "Vitest names the setup files of its config and of every project"
  local app="$WORK/vitest-setup"
  mkdir -p "$app/node_modules/vitest"
  printf '{ "name": "vitest", "exports": { "./node": "./node.js" } }\n' >"$app/node_modules/vitest/package.json"
  printf '%s\n' 'const at = (name) => process.cwd() + "/" + name;' 'exports.createVitest = async () => {' \
    '  return {' '    config: { setupFiles: [at("setup.ts")], globalSetup: at("boot.ts") },' \
    '    projects: [{ config: { setupFiles: process.env.VITEST ? [at("setup.ts"), at("env.ts")] : [] } }, { config: { setupFiles: [at("src/db.ts")] } }],' \
    '    close: async () => {},' '  };' '};' >"$app/node_modules/vitest/node.js"
  assert_eq "$(vitest_names "$app")" "" "the setup files of an app with no Vitest config"
  printf 'export default {};\n' >"$app/vite.config.ts"
  assert_eq "$(vitest_names "$app")" "setup.ts
boot.ts
env.ts
src/db.ts" "the setup files Vitest names"
  printf 'throw new Error("no config");\n' >"$app/node_modules/vitest/node.js"
  assert_eq "$(vitest_names "$app")" "" "the setup files of a config that fails"
}

run_tests test_setup_files
