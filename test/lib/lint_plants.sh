#!/usr/bin/env bash

section_lint_plants() {
  local lang="$1" app
  committed_app
  case "$lang" in
    shell)
      cat >"$app/loose" <<'EOF'
#!/usr/bin/env bash
echo $1
EOF
      chmod +x "$app/loose"
      expect_fail leaf "$app" "$lang" ci --force
      grep -q "SC2086" "${LAST_LOG}" || die "shell let a shellcheck finding through"
      rm "$app/loose"
      expect_ok forgetting leaf "$app" "$lang" lint --all
      ;;
    svelte) svelte_lint_plants "$app" ;;
    typescript)
      echo "plain text" >"$app/notes.txt"
      printf 'a {\n  color: red;\n}\n' >"$app/styles.css"
      printf '# Notes\n\n#Heading\n' >"$app/NOTES.md"
      printf '%s\n' '#!/usr/bin/env bash' 'echo deployed' >"$app/deploy"
      printf '%s\n' 'helper() {' '  echo hi' '}' >"$app/helpers.sh"
      printf '%s\n' 'const unused = 1;' >"$app/src/unused.ts"
      data_plants "$app"
      kit_plants "$app" "$lang"
      expect_fail leaf "$app" "$lang" ci --force
      kit_checked "$app" "$lang"
      data_checked "$app" "$lang"
      grep -q "notes.txt: no formatter (Prettier)" "${LAST_LOG}" || die "$lang let a file with no formatter through"
      grep -q "styles.css: no linter (no ESLint rules apply)" "${LAST_LOG}" || die "$lang let a file with no linter through"
      grep -q "'unused' is assigned a value but never used" "${LAST_LOG}" || die "$lang lint stopped at its first failing tool"
      ! grep -q "NOTES.md" "${LAST_LOG}" || die "$lang lint linted Markdown the guards lint"
      ! grep -q "deploy: no" "${LAST_LOG}" || die "$lang held a bash script to Prettier and ESLint"
      ! grep -q "helpers.sh: no" "${LAST_LOG}" || die "$lang held a .sh file with no shebang to its linter"
      rm "$app/notes.txt" "$app/styles.css" "$app/NOTES.md" "$app/deploy" "$app/helpers.sh" "$app/src/unused.ts"
      mv "$app/eslint.config.js" "$WORK/eslint.config.keep"
      printf '%s\n' 'export default [{ files: ["**/*.xyz"], rules: { "no-console": "error" } }];' >"$app/eslint.config.js"
      echo "export const a = 1;" >"$app/src/plain.xyz"
      expect_fail leaf "$app" "$lang" lint src/plain.xyz
      grep -q "src/plain.xyz: no formatter (Prettier)" "${LAST_LOG}" || die "$lang let a file only ESLint checks through"
      printf '%s\n' 'import js from "@eslint/js";' 'import json from "@eslint/json";' \
        'import { defineConfig } from "eslint/config";' 'import tseslint from "typescript-eslint";' '' \
        'export default defineConfig([' \
        '  { files: ["src/**/*.ts"], extends: [js.configs.recommended, tseslint.configs.recommended] },' \
        '  { files: ["src/**/*.ts"], processor: { preprocess: () => [], postprocess: () => [] } },' \
        '  { files: ["tests/**/*.ts"], plugins: { json }, language: "json/json" },' \
        '  { files: ["**/*.js"], extends: [js.configs.recommended] },' \
        '  { ...tseslint.configs.eslintRecommended, files: ["**/*.js"] },' \
        '  { files: ["**/*.json"], rules: { "no-console": "error" } },' \
        ']);' >"$app/eslint.config.js"
      expect_fail leaf "$app" "$lang" lint src/add.ts tests/add.test.ts eslint.config.js package.json
      grep -q "src/add.ts: ESLint runs a processor on it" "${LAST_LOG}" || die "$lang let an ESLint processor hide code"
      grep -q "tests/add.test.ts: ESLint parses it as another language" "${LAST_LOG}" ||
        die "$lang let ESLint parse TypeScript as another language"
      grep -q "eslint.config.js: recommended ESLint rules not on: .*no-undef" "${LAST_LOG}" ||
        die "$lang let a preset turn recommended ESLint rules off"
      grep -q "package.json: recommended ESLint rules not on: json/" "${LAST_LOG}" ||
        die "$lang let one ESLint rule stand for the recommended set"
      mv "$WORK/eslint.config.keep" "$app/eslint.config.js"
      rm "$app/src/plain.xyz"
      printf '{ bad json\n' >"$app/.prettierrc"
      echo "const unused = 1;" >"$app/src/unused.ts"
      expect_fail leaf "$app" "$lang" lint src/unused.ts
      grep -q "YAML Error in .*\.prettierrc" "${LAST_LOG}" || die "$lang hid a Prettier config it cannot read"
      grep -q "no-unused-vars" "${LAST_LOG}" || die "$lang skipped ESLint after Prettier failed"
      rm "$app/.prettierrc" "$app/src/unused.ts"
      printf '{ "requirePragma": true }\n' >"$app/.prettierrc"
      expect_fail leaf "$app" "$lang" lint src/add.ts
      grep -q "src/add.ts: no formatter (Prettier)" "${LAST_LOG}" || die "$lang let Prettier skip files without a pragma"
      printf '{ "checkIgnorePragma": true }\n' >"$app/.prettierrc"
      expect_fail leaf "$app" "$lang" lint src/add.ts
      grep -q "src/add.ts: no formatter (Prettier)" "${LAST_LOG}" || die "$lang let Prettier skip files with an ignore pragma"
      rm "$app/.prettierrc"
      [ ! -f "$app/.gitignore" ] || cp "$app/.gitignore" "$WORK/gitignore.keep"
      printf 'src/ignored.ts\n' >>"$app/.gitignore"
      printf 'export const ignored = 1;\n' >"$app/src/ignored.ts"
      expect_fail leaf "$app" "$lang" lint src/ignored.ts
      grep -q "src/ignored.ts: no formatter (Prettier)" "${LAST_LOG}" || die "$lang let a file Prettier ignores through"
      rm "$app/src/ignored.ts"
      if [ -f "$WORK/gitignore.keep" ]; then
        mv "$WORK/gitignore.keep" "$app/.gitignore"
      else
        rm "$app/.gitignore"
      fi
      printf 'a {\n  color: red;\n}\n' >"$app/src/style.css"
      expect_fail leaf "$app" "$lang" lint src/style.css
      grep -qxF "src/style.css: ESLint needs @eslint/css for its recommended rules" "${LAST_LOG}" ||
        die "$lang linted a CSS file without the ESLint plugin its rules need"
      mkdir -p "$app/node_modules/@eslint/css"
      printf '{ "name": "@eslint/css", "type": "module", "main": "index.js" }\n' >"$app/node_modules/@eslint/css/package.json"
      printf '%s\n' 'import json from "@eslint/json";' 'const css = { ...json, languages: { css: json.languages.json } };' \
        'export default { ...css, configs: { recommended: { plugins: { css }, rules: {} } } };' \
        >"$app/node_modules/@eslint/css/index.js"
      printf 'export const = 1;\n' >"$app/src/broken.ts"
      expect_fail leaf "$app" "$lang" lint src/style.css src/broken.ts
      grep -qF "src/style.css: no linter (no ESLint rules apply)" "${LAST_LOG}" || die "$lang passed a CSS file no rule covers"
      ! grep -qF "ESLint needs @eslint/css" "${LAST_LOG}" || die "$lang did not find the CSS plugin the app has"
      grep -qF "src/broken.ts:1: comments not checked: " "${LAST_LOG}" || die "$lang did not say it could not read a broken file"
      rm -r "$app/node_modules/@eslint/css"
      rm "$app/src/style.css" "$app/src/broken.ts"
      cp "$app/eslint.config.js" "$WORK/eslint.config.keep"
      perl -0pi -e 's/\]\);\n\z/  { files: ["src\/**\/*.ts"], rules: { "no-console": "warn" } },\n]);\n/' "$app/eslint.config.js"
      grep -q '"no-console": "warn"' "$app/eslint.config.js" || die "$lang ESLint warning plant did not land"
      printf '%s\n' 'export function shout(): void {' '  console.log("hi");' '}' >"$app/src/shout.ts"
      expect_fail leaf "$app" "$lang" lint src/shout.ts
      grep -q "ESLint found too many warnings (maximum: 0)" "${LAST_LOG}" || die "$lang lint let an ESLint warning through"
      mv "$WORK/eslint.config.keep" "$app/eslint.config.js"
      rm "$app/src/shout.ts"
      html_page "$app" "$lang"
      script_comments "$app" "$lang"
      lint_leaves_no_cache "$app" "$lang"
      ;;
    javascript)
      echo "plain text" >"$app/notes.txt"
      printf '# Notes\n\n#Heading\n' >"$app/NOTES.md"
      printf '%s\n' '#!/usr/bin/env bash' 'echo deployed' >"$app/deploy"
      printf '%s\n' 'helper() {' '  echo hi' '}' >"$app/helpers.sh"
      printf '%s\n' 'export const dupe = { a: 1, a: 2 };' >"$app/src/dupe.js"
      data_plants "$app"
      kit_plants "$app" "$lang"
      expect_fail leaf "$app" "$lang" ci --force
      kit_checked "$app" "$lang"
      data_checked "$app" "$lang"
      grep -q "notes.txt: no formatter or linter (Biome)" "${LAST_LOG}" || die "$lang let a file with no formatter through"
      grep -q "noDuplicateObjectKeys" "${LAST_LOG}" || die "$lang lint stopped at its first failing tool"
      ! grep -q "NOTES.md" "${LAST_LOG}" || die "$lang lint linted Markdown the guards lint"
      ! grep -q "deploy: no" "${LAST_LOG}" || die "$lang held a bash script to Biome"
      ! grep -q "helpers.sh: no" "${LAST_LOG}" || die "$lang held a .sh file with no shebang to its linter"
      rm "$app/notes.txt" "$app/NOTES.md" "$app/deploy" "$app/helpers.sh" "$app/src/dupe.js"
      lint_leaves_no_cache "$app" "$lang"
      printf 'const unused = 1;\nexport const kept = 2;\n' >"$app/src/warn.js"
      expect_fail leaf "$app" "$lang" lint src/warn.js
      grep -q "noUnusedVariables" "${LAST_LOG}" || die "$lang let a Biome warning through"
      rm "$app/src/warn.js"
      printf 'export function shout() {\n  console.log("hi");\n}\n' >"$app/src/shout.js"
      expect_ok leaf "$app" "$lang" lint src/shout.js
      ! grep -qF "its \`all\` preset" "$BIN_STUBS/README.md" ||
        die "the README says Biome runs every rule, yet $lang lint passes what only its all preset finds"
      rm "$app/src/shout.js"
      html_page "$app" "$lang"
      printf '%s\n' '<!doctype html>' '<html>' '  <head>' '    <title>App</title>' '  </head>' '  <body><img src="a.png"></body>' '</html>' \
        >"$app/index.html"
      expect_fail leaf "$app" "$lang" lint index.html
      grep -q "useHtmlLang" "${LAST_LOG}" || die "$lang lint read no HTML"
      grep -q "useAltText" "${LAST_LOG}" || die "$lang lint let an image with no text through"
      mkdir -p "$app/public"
      mv "$app/index.html" "$app/public/index.html"
      expect_ok leaf "$app" "$lang" lint --all
      rm -r "$app/public"
      ;;
    ios)
      mkdir -p "$app/App"
      printf 'let Bad_Name = 1\n' >"$app/App/Bad.swift"
      git -C "$app" add App
      git -C "$app" commit -q -m "committed swift plant"
      expect_ok leaf "$app" "$lang" lint
      expect_ok leaf "$app" "$lang" lint "$(source_of "$lang")"
      expect_fail leaf "$app" "$lang" lint App/Bad.swift
      grep -q "App/Bad.swift:1:5: error: \[AlwaysUseLowerCamelCase\]" "${LAST_LOG}" || die "$lang lint skipped a path it was given"
      git -C "$app" rm -rqf App
      git -C "$app" commit -q -m "committed swift plant gone"
      mkdir -p "$app/App"
      printf 'let Bad_Name = 1\n' >"$app/App/Bad.swift"
      expect_fail leaf "$app" "$lang" lint
      grep -q "App/Bad.swift:1:5: error: \[AlwaysUseLowerCamelCase\]" "${LAST_LOG}" || die "$lang lint skipped a changed file"
      expect_fail leaf "$app" "$lang" lint --all
      grep -q "App/Bad.swift:1:5: error: \[AlwaysUseLowerCamelCase\]" "${LAST_LOG}" ||
        die "$lang let a swift-format finding outside Sources through"
      rm -r "$app/App"
      mkdir -p "$WORK/cut-listing/stubs"
      cat >"$WORK/cut-listing/stubs/git" <<EOF
#!/usr/bin/env bash
if [ "\$1" = ls-files ]; then
  kill -INT 0
fi
exec "$(command -v git)" "\$@"
EOF
      chmod +x "$WORK/cut-listing/stubs/git"
      in_run "$WORK/cut-listing/tmp" run_log env PATH="$WORK/cut-listing/stubs:$PATH" APP_DIR="$app" \
        perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV" "$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/lint" --all
      [ "$LAST_RC" -ne 0 ] || die "$lang lint passed a run cut short while listing its files"
      [ -z "$(scripts_left "$WORK/cut-listing/tmp")" ] || die "$lang lint left temp files when cut short: $(scripts_left "$WORK/cut-listing/tmp")"
      ;;
    python)
      notebook "$app"
      expect_fail leaf "$app" "$lang" lint notes.ipynb
      grep -q "F401" "${LAST_LOG}" || die "$lang lint skipped a notebook"
      rm "$app/notes.ipynb"
      python_outside_tool "$app" ruff lint --all
      mkdir -p "$app/src/shop/migrations"
      printf '%s\n' '# Generated by Django 6.1.4 on 2026-01-01 00:00' '' 'from django.db import migrations' '' '' \
        'class Migration(migrations.Migration):' '    dependencies = [("shop", "0000_first")]' >"$app/src/shop/migrations/0001_initial.py"
      expect_ok leaf "$app" "$lang" lint --all
      expect_fail leaf "$app" "$lang" test src/shop/migrations/0001_initial.py
      grep -qxF "bin/test: src/shop/migrations/0001_initial.py is neither a source nor a test" "${LAST_LOG}" ||
        die "$lang asked for a Django migration's own test"
      printf 'import os\n' >>"$app/src/shop/migrations/0001_initial.py"
      expect_fail leaf "$app" "$lang" lint --all
      grep -q "F401" "${LAST_LOG}" || die "$lang lint skipped a Django migration"
      printf 'class Page:\n    names = [1]\n' >"$app/src/shop/migrations/page.py"
      expect_fail leaf "$app" "$lang" lint src/shop/migrations/page.py
      grep -q "RUF012" "${LAST_LOG}" || die "$lang let a class of its own through as a Django migration"
      rm -r "$app/src/shop"
      ;;
    rust)
      rust_member "$app" '#[must_use]' 'pub fn twice(n: i32) -> i32 {' '    return n * 2;' '}'
      expect_fail leaf "$app" "$lang" lint
      grep -q "needless_return" "${LAST_LOG}" || die "$lang lint skipped a workspace member"
      rust_member_gone "$app"
      mkdir -p "$app/tests"
      printf '%s\n' 'fn needless() -> i32 {' '    return 1;' '}' '' '#[test]' 'fn needless_is_one() {' \
        '    assert_eq!(needless(), 1);' '}' >"$app/tests/needless.rs"
      expect_fail leaf "$app" "$lang" lint
      grep -q "tests/needless.rs" "${LAST_LOG}" || die "$lang lint skipped an integration test target"
      grep -q "needless_return" "${LAST_LOG}" || die "$lang lint ran without Clippy's default lints on a test target"
      rm "$app/tests/needless.rs"
      expect_ok leaf "$app" "$lang" lint src/lib.rs Cargo.toml
      ;;
    rails)
      cp "$app/.rubocop.yml" "$WORK/rubocop.keep"
      grep -v NewCops "$WORK/rubocop.keep" >"$app/.rubocop.yml"
      printf '%s\n' '# frozen_string_literal: true' '' 'class Chars' '  def self.all' "    'abc'.split('')" '  end' 'end' \
        >"$app/app/models/chars.rb"
      expect_fail leaf "$app" "$lang" lint app/models/chars.rb
      grep -q "Style/StringChars" "${LAST_LOG}" || die "$lang let a pending RuboCop cop stay off"
      rm "$app/app/models/chars.rb"
      mkdir -p "$app/lib/tasks"
      printf '%s\n' 'task :hello do' '  puts "hi"' 'end' >"$app/lib/tasks/hello.rake"
      expect_fail leaf "$app" "$lang" lint lib/tasks/hello.rake
      grep -q "lib/tasks/hello.rake" "${LAST_LOG}" || die "$lang lint skipped a Ruby file that is not .rb"
      rm -r "$app/lib/tasks"
      cp "$app/bin/rails" "$WORK/rails.keep"
      printf 'unused = 1\n' >>"$app/bin/rails"
      mkdir -p "$app/app/views"
      printf 'json.unused do\n  other = 1\nend\n' >"$app/app/views/show.json.jbuilder"
      expect_fail leaf "$app" "$lang" lint bin/rails app/views/show.json.jbuilder README.md
      grep -q "bin/rails" "${LAST_LOG}" || die "$lang lint skipped a Ruby script known by its shebang"
      grep -q "show.json.jbuilder" "${LAST_LOG}" || die "$lang lint skipped a Ruby file RuboCop includes by name"
      mv "$WORK/rails.keep" "$app/bin/rails"
      rm -r "$app/app/views"
      mv "$WORK/rubocop.keep" "$app/.rubocop.yml"
      brakeman_plant "$app"
      expect_fail leaf "$app" "$lang" lint app/controllers/run_controller.rb
      grep -q "✓ rails (rubocop)" "${LAST_LOG}" || die "$lang Brakeman plant tripped RuboCop"
      grep -q "Command Injection" "${LAST_LOG}" || die "$lang lint let a Brakeman warning through"
      rm -r "$app/app/controllers"
      printf '%s\n' '# frozen_string_literal: true' '' 'module Unused' '  def self.call' '    unused = 1' '    2' '  end' 'end' \
        >"$app/app/models/unused.rb"
      printf '# Notes\n\n#Heading\n' >"$app/NOTES.md"
      brakeman_plant "$app"
      mkdir "$app/db"
      printf '%s\n' '# This file is auto-generated' 'ActiveRecord::Schema[8.1].define(version: 2026_01_01_000000) do' \
        '  create_table "items", force: :cascade do |t|' '    t.string "name"' '  end' 'end' >"$app/db/schema.rb"
      cp "$app/db/schema.rb" "$WORK/schema.keep"
      expect_ok leaf "$app" "$lang" format db/schema.rb
      cmp -s "$app/db/schema.rb" "$WORK/schema.keep" || die "rails format rewrote the schema Rails writes"
      expect_fail leaf "$app" "$lang" ci --force
      ! grep -q "db/schema.rb" "${LAST_LOG}" || die "rails lint or format failed the schema Rails writes"
      grep -q "step 'lint' failed" "${LAST_LOG}" || die "rails lint passed a RuboCop finding"
      grep -q "Lint/UselessAssignment" "${LAST_LOG}" || die "rails lint did not show the RuboCop finding"
      grep -q "Command Injection" "${LAST_LOG}" || die "rails lint stopped at its first failing tool"
      ! grep -q "NOTES.md" "${LAST_LOG}" || die "rails lint linted Markdown the guards lint"
      rm -r "$app/app/models/unused.rb" "$app/NOTES.md" "$app/app/controllers" "$app/db"
      ;;
  esac
}
