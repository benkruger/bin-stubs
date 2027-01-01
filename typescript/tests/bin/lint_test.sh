#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_lint_plants() {
  local app name
  committed_app
  plant "$LINT" "$LINT_BODY"
  plant styles.css 'a {' '  color: red;' '}'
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
  said "styles.css: no linter (no ESLint rules apply)" "lint let a file with no linter through"
  for name in notes.txt src/pages/notes.txt; do
    grep -q "^$name: no formatter" "${LAST_LOG}" || die "$lang lint let $name, which has no formatter, through"
  done
  for name in .editorconfig .ci-knobs favicon.ico logo.png robots.txt roster.csv NOTES.md "deploy: no" "helpers.sh: no"; do
    unsaid "$name" "lint failed $name, which is not its to check"
  done
}

section_eslint_config() {
  local repo app
  committed_app
  plant eslint.config.js 'export default [{ files: ["**/*.xyz"], rules: { "no-console": "error" } }];'
  plant src/plain.xyz 'export const a = 1;'
  expect_fail leaf lint src/plain.xyz
  said "src/plain.xyz: no formatter (Prettier)" "lint let a file only ESLint checks through"
  plant eslint.config.js 'import js from "@eslint/js";' 'import { defineConfig } from "eslint/config";' \
    'import tseslint from "typescript-eslint";' '' 'export default defineConfig([' \
    '  { files: ["**/*.js"], extends: [js.configs.recommended] },' \
    '  { ...tseslint.configs.eslintRecommended, files: ["**/*.js"] },' \
    '  { files: ["**/*.json"], rules: { "no-console": "error" } },' ']);'
  expect_fail leaf lint eslint.config.js package.json
  grep -q "eslint.config.js: recommended ESLint rules not on: .*no-undef" "${LAST_LOG}" ||
    die "$lang let a preset turn recommended ESLint rules off"
  said "package.json: recommended ESLint rules not on: json/" "lint let one ESLint rule stand for the recommended set"
  put_back
  perl -0pi -e 's/\]\);\n\z/  { files: ["src\/**\/*.ts"], rules: { "no-console": "warn" } },\n]);\n/' "$app/eslint.config.js"
  grep -q '"no-console": "warn"' "$app/eslint.config.js" || die "$lang ESLint warning plant did not land"
  plant src/shout.ts 'export function shout(): void {' '  console.log("hi");' '}'
  expect_fail leaf lint src/shout.ts
  said "ESLint found too many warnings (maximum: 0)" "lint let an ESLint warning through"
}

section_prettier_config() {
  local repo app
  committed_app
  plant .prettierrc '{ bad json'
  plant "$LINT" "$LINT_BODY"
  expect_fail leaf lint "$LINT"
  grep -q "YAML Error in .*\.prettierrc" "${LAST_LOG}" || die "$lang hid a Prettier config it cannot read"
  said "no-unused-vars" "lint skipped ESLint after Prettier failed"
  put_back
  plant .prettierignore 'src/ignored.ts'
  plant src/ignored.ts 'export const ignored = 1;'
  expect_fail leaf lint src/ignored.ts
  said "src/ignored.ts: no formatter (Prettier)" "lint let a file Prettier ignores through"
}

section_css() {
  local app
  committed_app
  plant src/style.css 'a {' '  color: red;' '}'
  expect_fail leaf lint src/style.css
  said "src/style.css: ESLint needs @eslint/css for its recommended rules" "lint read a CSS file without the plugin its rules need"
  plant node_modules/@eslint/css/package.json '{ "name": "@eslint/css", "type": "module", "main": "index.js" }'
  plant node_modules/@eslint/css/index.js 'import json from "@eslint/json";' \
    'const css = { ...json, languages: { css: json.languages.json } };' \
    'export default { ...css, configs: { recommended: { plugins: { css }, rules: {} } } };'
  plant src/broken.ts 'export const = 1;'
  expect_fail leaf lint src/style.css src/broken.ts
  said "src/style.css: no linter (no ESLint rules apply)" "lint passed a CSS file no rule covers"
  unsaid "ESLint needs @eslint/css" "lint did not find the CSS plugin the app has"
  said "src/broken.ts:1: comments not checked: " "lint did not say it could not read a broken file"
}

section_comments() {
  local repo app
  committed_app
  plant index.html '<!doctype html>' '<html lang="en">' '  <head>' '    <title>App</title>' '  </head>' '  <body></body>' '</html>'
  expect_ok leaf format index.html
  in_run "$WORK/lint-tmp" run_log env -u NODE_COMPILE_CACHE "$app/bin/lint"
  assert_rc 0 "$lang lint on a clean app with a page"
  [ -z "$(left_in "$WORK/lint-tmp")" ] || die "$lang lint left temp files, a compile cache among them: $(left_in "$WORK/lint-tmp")"
  comment_plants
  printf 'made.* linguist-generated\n' >>"$repo/.gitattributes"
  expect_fail leaf lint src/forms
  assert_eq "$(sed -nE 's|^src/forms/(.*): a comment.*|\1|p' "${LAST_LOG}" | sort)" \
    "$(cd "$app/src/forms" && grep -Hn flagged tool.ts P* | sed -E 's|^([^:]+:[0-9]+):.*|\1|' | sort)" "the comments $lang lint found"
}

comment_plants() {
  mkdir -p "$app/src/forms"
  sed -e "s,@,/,g" >"$app/src/forms/Page.tsx" <<'EOF'
export const Page = () => <p>See https://example.com and it's fine</p>;
export const less = (a, b) => a < b && b / 2 > 1;
export const Link = () => <a href="https://example.com">home</a>;
export const slash = (ok, x) => (/\/\/ it's/.test(x) ? half(ok) / 2 / 1 : 0);
@@ flagged
EOF
  sed -e "s,@,/,g" >"$app/src/forms/Pick.tsx" <<'EOF'
const same = <T,>(v: T) => v;
export const Pair = () => (
  <Select
    @@ flagged
    options={o}
    link="https://example.com"
    @* flagged *@
  >
    It's https://example.com
  </Select>
);
export const Icon = () => (
  <path
    d="M0 0
      L1 1"
    fill="none"
    @@ flagged
    stroke={same(1)}
  />
);
EOF
  sed -e "s,@,/,g" >"$app/src/forms/tool.ts" <<'EOF'
#!/usr/bin/env node
export const link = "https://example.com";
@@ flagged
EOF
  cp "$app/src/forms/tool.ts" "$app/src/forms/made.ts"
}

run_sections lint_plants eslint_config prettier_config css comments refusals fresh
