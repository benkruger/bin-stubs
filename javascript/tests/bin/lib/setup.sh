#!/usr/bin/env bash

load node

calling_test() {
  printf '%s\n' 'import assert from "node:assert/strict";' 'import test from "node:test";' "import { $1 } from \"$2\";" '' \
    "test(\"$1\", () => {" "  assert.equal($1($3), $4);" '});'
}

idle_test() {
  printf '%s\n' 'import assert from "node:assert/strict";' 'import test from "node:test";' '' \
    "test(\"$1\", () => {" "  assert.equal(1, $2);" '});'
}

export EXT=js
export SOURCE=src/index.js TWIN=tests/index.test.js
export LINT=src/dupe.js LINT_BODY='export const dupe = { a: 1, a: 2 };' LINT_FIND=noDuplicateObjectKeys
export EXTRA=src/extra.js EXTRA_TWIN=tests/extra.test.js
export EXTRA_BODY=$'export function extra() {\n  return 1;\n}'

returning() { plant "$1" "export function $2() {" "  return $3;" '}'; }

doubling() { plant "$1" 'export function double(n) {' '  return n > 0 ? n * 2 : 0;' '}'; }

set_up_by() { npm_set "scripts.test=node --import ./$1 --test"; }

mocha_stub() {
  local dir="$1/node_modules/mocha"
  mkdir -p "$dir/lib/cli"
  printf '{ "name": "mocha", "version": "12.0.3" }\n' >"$dir/package.json"
  printf '%s\n' 'const { readFileSync } = require("node:fs");' \
    'const config = JSON.parse(readFileSync("mocha.settings", "utf8"));' \
    'console.log("[dotenv] injecting env (2) from .env");' \
    'if (process.env.CI && config.needs) throw new Error("DATABASE_URL is required");' \
    'if (config.module) Object.assign(config, require(process.cwd() + "/" + config.module).default);' \
    'exports.loadOptions = (argv) => { if (config.broken) throw new Error("bad YAML\nat line 1"); return { timeout: 2000, ...config, ...(process.env.CI ? config.ci : {}), ...(argv.includes("-t") ? { timeout: argv[argv.indexOf("-t") + 1] } : {}) }; };' \
    >"$dir/lib/cli/options.cjs"
  saying "$1/node_modules/.bin/mocha" "exec node --test \"\$@\""
  printf '{}\n' >"$1/mocha.settings"
}
