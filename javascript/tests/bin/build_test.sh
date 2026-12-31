#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

section_build_plants() {
  local app ext
  committed_app
  npm_set "scripts.build=echo the-build-script-ran"
  plant src/broken.js 'export const broken = (;'
  expect_fail leaf build
  grep -qx "the-build-script-ran" "${LAST_LOG}" || die "$lang build skipped the package's build script"
  said "src/broken.js:1" "build did not name the file node cannot parse"
  said "SyntaxError" "build let a build script stand in for node --check"
  rm "$app/src/broken.js"
  for ext in js mjs cjs; do
    plant "src/pattern.$ext" 'const pattern = /(/;'
    expect_fail leaf build
    said "Unterminated group" "build passed a .$ext file Node cannot parse"
    rm "$app/src/pattern.$ext"
  done
  npm_set "scripts.build=echo the-build-script-ran && false"
  expect_fail leaf build
  grep -qx "the-build-script-ran" "${LAST_LOG}" || die "$lang build skipped the package's failing build script"
}

section_jsx() {
  local app name biome
  committed_app
  biome="$app/node_modules/.bin/biome"
  for name in src/App.js "src/my pages/Home.js" src/View.js; do
    plant "$name" 'export function App({ name }) {' '  return <p className="hi">Hello {name}</p>;' '}'
  done
  expect_ok leaf build
  rm "$biome"
  saying "$biome" "echo started >>\"$WORK/biome.starts\"" "exec \"\${BASH_SOURCE[0]%/*}/../@biomejs/biome/bin/biome\" \"\$@\""
  expect_ok leaf build
  assert_eq "$(wc -l <"$WORK/biome.starts" | tr -d ' ')" 1 "how often bin/build starts Biome for three files of JSX"
  plant src/App.js 'export function App() {' '  return <p>Hello</p;' '}'
  expect_fail leaf build
  said "src/App.js:2" "build passed broken JSX"
}

run_sections build_plants jsx
