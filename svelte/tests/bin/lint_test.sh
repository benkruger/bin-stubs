#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_lint_plants() {
  local app name
  committed_app
  plant "$LINT" "$LINT_BODY"
  plant src/style.css 'a {' '  color: red;' '}'
  plant .editorconfig 'root = true'
  plant .ci-knobs 'elsewhere files=2'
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
  said "src/style.css: ESLint needs @eslint/css for its recommended rules" "lint read a CSS file without the plugin its rules need"
  for name in notes.txt src/pages/notes.txt; do
    grep -q "^$name: no formatter" "${LAST_LOG}" || die "svelte lint let $name, which has no formatter, through"
  done
  for name in .editorconfig .ci-knobs favicon.ico logo.png robots.txt roster.csv NOTES.md "deploy: no" "helpers.sh: no"; do
    unsaid "$name" "lint failed $name, which is not its to check"
  done
}

section_configs() {
  local app rule
  committed_app
  mv "$app/.prettierrc.json" "$WORK/prettierrc.keep"
  expect_fail leaf lint "$SOURCE"
  said "$SOURCE: no formatter (Prettier)" "lint passed a component Prettier has no plugin for"
  mv "$WORK/prettierrc.keep" "$app/.prettierrc.json"
  perl -0pi -e 's/\]\);\n\z/  { files: ["**\/*.svelte"], rules: { "svelte\/no-at-html-tags": "off", "no-debugger": "off" } },\n]);\n/' \
    "$app/eslint.config.js"
  expect_fail leaf lint "$SOURCE"
  for rule in no-debugger svelte/no-at-html-tags; do
    grep -q "$SOURCE: recommended ESLint rules not on: .*$rule" "${LAST_LOG}" || die "svelte let the recommended rule $rule be off"
  done
  plant eslint.config.js 'export default [];'
  expect_fail leaf lint package.json
  said "package.json: no linter (no ESLint rules apply)" "lint passed a file no rule covers"
}

section_css() {
  local app
  committed_app
  plant node_modules/@eslint/css/package.json '{ "name": "@eslint/css", "type": "module", "main": "index.js" }'
  plant node_modules/@eslint/css/index.js 'import json from "@eslint/json";' \
    'const css = { ...json, languages: { css: json.languages.json } };' \
    'export default { ...css, configs: { recommended: { plugins: { css }, rules: {} } } };'
  plant src/style.css 'a {' '  color: red;' '}'
  plant src/broken.js 'export const = 1;'
  expect_fail leaf lint src/style.css src/broken.js
  said "src/style.css: no linter (no ESLint rules apply)" "lint passed a CSS file no rule covers"
  said "src/broken.js:1: comments not checked: " "lint did not say it could not read a broken file"
  plant .prettierrc.json '{ bad json'
  expect_fail leaf lint "$SOURCE"
  grep -q "Error in .*\.prettierrc" "${LAST_LOG}" || die "svelte hid a Prettier config it cannot read"
}

section_comments() {
  local repo app
  committed_app
  plant index.html '<!doctype html>' '<html lang="en">' '  <head>' '    <title>App</title>' '  </head>' '  <body></body>' '</html>'
  expect_ok leaf format index.html
  in_run "$WORK/lint-tmp" run_log env -u NODE_COMPILE_CACHE "$app/bin/lint"
  assert_rc 0 "svelte lint on a clean app with a page"
  [ -z "$(left_in "$WORK/lint-tmp")" ] || die "svelte lint left temp files, a compile cache among them: $(left_in "$WORK/lint-tmp")"
  mkdir "$app/src/forms"
  sed -e "s,@,/,g" >"$app/src/forms/tool.js" <<'EOF'
#!/usr/bin/env node
export const link = "https://example.com";
@@ flagged
EOF
  cp "$app/src/forms/tool.js" "$app/src/forms/made.js"
  printf 'made.* linguist-generated\n' >>"$repo/.gitattributes"
  expect_fail leaf lint src/forms
  assert_eq "$(sed -nE 's|^src/forms/(.*): a comment.*|\1|p' "${LAST_LOG}")" "tool.js:3" "the comments svelte lint found"
}

section_typed() {
  local app
  committed_app
  with_typescript
  expect_ok leaf lint
  typed_component src/Any.svelte 'let x: any = 1;' '<p>{x}</p>'
  expect_fail leaf lint src/Any.svelte
  said "no-explicit-any" "lint ran no TypeScript rule on a TypeScript component"
  perl -0pi -e 's/      tseslint\.configs\.recommended,\n//' "$app/eslint.config.js"
  expect_fail leaf lint src/Any.svelte
  grep -q "src/Any.svelte: recommended ESLint rules not on: .*@typescript-eslint/no-explicit-any" "${LAST_LOG}" ||
    die "svelte let the TypeScript rules be off in a TypeScript component"
}

run_sections lint_plants configs css comments typed refusals fresh
