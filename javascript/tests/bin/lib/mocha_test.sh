#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"

mocha_says() {
  printf '%s\n' "$2" >"$1/mocha.settings"
  jq -n --arg test "$3" --arg unit "${4:-}" '{scripts: {test: $test, "test:unit": $unit}}' >"$1/package.json"
  (cd "$1" && bash -c '. "$1"; mocha_settings' _ "$BIN_STUBS/javascript/bin/lib/mocha.sh")
}

test_mocha_settings() {
  say "bin/test asks Mocha for its settings and names a raised limit or a filter"
  local app="$WORK/mocha" runner=mocha
  mkdir "$app"
  mocha_stub "$app"
  assert_eq "$(mocha_says "$app" '{}' 'mocha --exit')" "" "what Mocha's defaults say"
  assert_eq "$(mocha_says "$app" '{ "broken": true }' 'mocha')" "Mocha cannot read its settings: bad YAML" "what a broken config says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 9000, "grep": "x" }' 'node --test')" "" "what another runner says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 500 }' 'mocha')" \
    "Mocha runs with timeout 500, not its default 2000; delete the setting" "what a limit below the default says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 0 }' 'mocha')" \
    "Mocha runs with timeout 0, not its default 2000; delete the setting" "what no limit says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 0 }' 'ts-mocha')" \
    "Mocha runs with timeout 0, not its default 2000; delete the setting" "what Mocha says under its other name"
  assert_eq "$(mocha_says "$app" '{ "fgrep": "x" }' "NODE_ENV=test node_modules/.bin/$runner -t \"9000\" tests")" \
    "Mocha runs with timeout 9000, not its default 2000; delete the setting
Mocha runs with fgrep, which leaves tests out of the run; remove the setting" "what a script's options say"
  assert_eq "$(mocha_says "$app" '{ "grep": "x" }' 'npm run lint && npm run test:unit -- -t 9000' 'c8 mocha')" \
    "Mocha runs with timeout 9000, not its default 2000; delete the setting
Mocha runs with grep, which leaves tests out of the run; remove the setting" "what a script that calls another says"
  mkdir "$app/api"
  assert_eq "$(mocha_says "$app/api" '{ "timeout": 60000 }' 'mocha')" \
    "Mocha runs with timeout 60000, not its default 2000; delete the setting" "what a Mocha installed above the app says"
}

test_mocha_reads_ci() {
  say "bin/test names a limit Mocha's config raises only when CI is set"
  local app="$WORK/mocha"
  mkdir "$app"
  mocha_stub "$app"
  assert_eq "$(CI="" mocha_says "$app" '{ "ci": { "timeout": 10000 } }' 'mocha')" \
    "Mocha runs with timeout 10000 when CI is set, not its default 2000; delete the setting" "what a config that reads CI says"
  printf 'export default { timeout: process.env.CI ? 20000 : 2000 };\n' >"$app/settings.mjs"
  assert_eq "$(CI="" mocha_says "$app" '{ "module": "settings.mjs" }' 'mocha')" \
    "Mocha runs with timeout 20000 when CI is set, not its default 2000; delete the setting" "what an ES module that reads CI says"
  CI="" run_log mocha_says "$app" '{ "needs": true }' 'mocha'
  assert_rc 0 "a config that fails when CI is set"
  assert_eq "$(grep "^bin/test\|^Mocha\|^DATABASE" "${LAST_LOG}")" \
    "bin/test: Mocha cannot read its settings when CI is set: DATABASE_URL is required; its limits there are not checked" \
    "what a config that fails when CI is set says"
}

script_names() {
  jq -n --arg test "$2" '{scripts: {test: $test, unit: "node --test"}}' >"$1/package.json"
  (cd "$1" && bash -c 'set -euo pipefail; . "$1"; runner_setup_files' _ "$BIN_STUBS/javascript/bin/lib/mocha.sh")
}

test_script_setup_files() {
  say "a test script names its setup files with the words it gives each runner"
  local app="$WORK/scripted"
  mkdir -p "$app/hooks"
  touch "$app/boot.js" "$app/hooks/index.js"
  assert_eq "$(script_names "$app" "node --test")" "" "the setup files of a plain script"
  assert_eq "$(script_names "$app" "node --import ./boot.js --test")" "boot.js" "the setup files a script gives node"
  assert_eq "$(script_names "$app" "cross-env NODE_OPTIONS=--require=./boot npm run unit")" "boot.js" "the setup files NODE_OPTIONS names"
  mocha_stub "$app"
  printf '{ "require": ["./hooks", "tsx"], "file": ["./boot"] }\n' >"$app/mocha.settings"
  assert_eq "$(script_names "$app" "mocha --require ./hooks")" "hooks/index.js
boot.js" "the setup files Mocha loads without an extension"
  saying "$app/node_modules/.bin/jest" "[ \"\$*\" = \"--config unit.config.js --showConfig\" ] || exit 1" \
    "printf '{ \"configs\": [{ \"setupFiles\": [\"%s/boot.js\"] }] }' \"\$PWD\""
  assert_eq "$(script_names "$app" "jest --config unit.config.js")" "boot.js" "the setup files of the config the script gives Jest"
}

run_tests test_mocha_settings test_mocha_reads_ci test_script_setup_files
