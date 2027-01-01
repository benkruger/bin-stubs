#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_lint_plants() {
  local app name
  committed_app
  plant "$LINT" "$LINT_BODY"
  plant .editorconfig 'root = true'
  plant .ci-knobs 'elsewhere files=2'
  plant .c8rc '{}'
  plant .nycrc '{}'
  plant public/robots.txt 'User-agent: *'
  plant e2e/fixtures/roster.csv 'name,rate'
  printf '\000\001' | tee "$app/public/favicon.ico" >"$app/src/logo.png"
  plant notes.txt 'plain text'
  plant src/pages/notes.txt 'plain text'
  plant NOTES.md '# Notes' '' '#Heading'
  plant deploy '#!/usr/bin/env bash' 'echo deployed'
  plant helpers.sh 'helper() {' '  echo hi' '}'
  expect_fail leaf ci --format --lint
  said "$LINT_FIND" "lint stopped at its first failing tool"
  for name in notes.txt src/pages/notes.txt; do
    grep -q "^$name: no formatter" "${LAST_LOG}" || die "$lang lint let $name, which has no formatter, through"
  done
  for name in .editorconfig .ci-knobs .c8rc .nycrc favicon.ico logo.png robots.txt roster.csv NOTES.md "deploy: no" "helpers.sh: no"; do
    unsaid "$name" "lint failed $name, which is not its to check"
  done
}

section_biome_warning() {
  local app
  committed_app
  in_run "$WORK/lint-tmp" run_log env -u NODE_COMPILE_CACHE "$app/bin/lint"
  assert_rc 0 "$lang lint on a clean app"
  [ -z "$(left_in "$WORK/lint-tmp")" ] || die "$lang lint left temp files, a compile cache among them: $(left_in "$WORK/lint-tmp")"
  plant src/warn.js 'const unused = 1;' 'export const kept = 2;'
  expect_fail leaf lint src/warn.js
  said "noUnusedVariables" "lint let a Biome warning through"
}

section_html() {
  local app
  committed_app
  plant index.html '<!doctype html>' '<html lang="en">' '  <head>' '    <title>App</title>' '  </head>' '  <body></body>' '</html>'
  expect_ok leaf format index.html
  expect_ok leaf lint index.html
  plant index.html '<!doctype html>' '<html>' '  <head>' '    <title>App</title>' '  </head>' \
    '  <body><img src="a.png"></body>' '</html>'
  expect_fail leaf lint index.html
  said "useHtmlLang" "lint read no HTML"
  said "useAltText" "lint let an image with no text through"
  mkdir "$app/public"
  mv "$app/index.html" "$app/public/index.html"
  expect_ok leaf lint
}

run_sections lint_plants biome_warning html refusals fresh
