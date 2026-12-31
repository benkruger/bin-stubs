#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

gated_kind() {
  bash -c '. "$1"; cd "$2"; shift 2
    for path in "$@"; do
      if is_ungated "$path"; then echo "$path ungated"; elif is_bash_script "$path"; then echo "$path bash"; else echo "$path gated"; fi
    done' _ "$BIN_STUBS/$lang/bin/lib/gated.sh" "$@"
}

test_gated() {
  say "bin/lint holds every file to its linter but bash scripts and the files it names"
  local dir="$WORK/gated"
  mkdir -p "$dir/app"
  : >"$dir/app/.nvmrc"
  : >"$dir/a.sh"
  printf '%s\n' '#!/usr/bin/env bash' >"$dir/deploy"
  printf 'plain text\n' >"$dir/notes.txt"
  assert_eq "$(gated_kind "$dir" app/.nvmrc guide.md a.sh deploy notes.txt | tr '\n' ' ')" \
    "app/.nvmrc ungated guide.md ungated a.sh bash deploy bash notes.txt gated " "what bin/lint does with each file"
}

data_kind() {
  bash -c '. "$1"; cd "$2"; shift 2
    for path in "$@"; do if is_data "$path"; then echo "$path data"; else echo "$path code"; fi; done' \
    _ "$BIN_STUBS/$lang/bin/lib/gated.sh" "$@"
}

test_data_files() {
  say "bin/lint counts a binary file, a plain file no tool reads and what sits in public/ or e2e/fixtures/ as data, and no source as data"
  local dir="$WORK/data" name
  mkdir -p "$dir/public" "$dir/e2e/fixtures" "$dir/src"
  for name in public/robots.txt e2e/fixtures/a.csv public/app.js src/notes.txt LICENSE .env.example src/a.svg \
    public/a.json e2e/fixtures/a.css src/a.json; do
    printf 'text\n' >"$dir/$name"
  done
  : >"$dir/src/empty"
  printf '\000\001' >"$dir/src/logo.png"
  assert_eq "$(data_kind "$dir" public/robots.txt e2e/fixtures/a.csv src/logo.png public/app.js src/notes.txt src/empty \
    LICENSE .env.example src/a.svg public/a.json e2e/fixtures/a.css src/a.json |
    tr '\n' ' ')" "public/robots.txt data e2e/fixtures/a.csv data src/logo.png data public/app.js code src/notes.txt code \
src/empty code LICENSE data .env.example data src/a.svg data public/a.json data \
e2e/fixtures/a.css data src/a.json code " "which files are data"
}

section_lockfile() {
  local app
  committed_app
  cp "$app/package-lock.json" "$WORK/lock.keep"
  expect_ok leaf lint package-lock.json
  expect_ok leaf format package-lock.json
  expect_ok leaf format --fix package-lock.json
  cmp -s "$app/package-lock.json" "$WORK/lock.keep" || die "$lang bin/format rewrote a lockfile npm writes"
  jq '.name = "renamed"' "$WORK/lock.keep" >"$app/package-lock.json"
  expect_ok leaf ci --changed
}

section_plain_files() {
  local app name
  committed_app
  for name in LICENSE LICENSE-MIT .npmrc .dockerignore .env.example .env.production Makefile CODEOWNERS docs/robots.txt \
    db/init.sql netlify.toml tests/__snapshots__/add.test.js.snap .vercelignore .gcloudignore .tool-versions .python-version \
    .gitmodules CHANGELOG AUTHORS nginx.conf Caddyfile db/rows.csv; do
    plant "$name" 'plain text'
  done
  plant src/assets/.gitkeep
  : >"$app/.nojekyll"
  plant .husky/pre-commit 'npm test'
  plant patches/left-pad+1.3.0.patch 'diff --git a/a.js b/a.js' '--- a/a.js' '+++ b/a.js' '@@ -1 +1 @@' '-a' '+b'
  printf 'FROM node:26\n' | tee "$app/Dockerfile" >"$app/api.Dockerfile"
  plant src/assets/logo.svg '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"><path d="M0 0h1v1z"/></svg>'
  plant docker-compose.yml 'x-base: &base' '  restart: always' 'services:' '  web:' '    <<: *base' '    ports:' '      - "3000:3000"'
  plant .github/workflows/ci.yaml 'name: ci' 'on:' '  push:' '    branches: [main]' 'jobs:' '  test:' "    runs-on: \${{ matrix.os }}" \
    '    steps:' '      - run: |' '          npm ci' "          npm test -- --x=\"a: b\""
  cp "$app/docker-compose.yml" "$app/docs/two words.yml"
  plant src/theme.scss "\$ink: red;" '' '.a {' "  color: \$ink;" '' '  .b {' '    color: blue;' '  }' '}'
  plant src/old.less '@ink: red;' '' '.a {' '  color: @ink;' '}'
  plant src/schema.graphql 'type Query {' '  user(id: ID!): String' '}'
  plant site.webmanifest '{' '  "name": "App"' '}'
  expect_ok leaf lint
  expect_ok leaf format
  for name in docker-compose.yml src/theme.scss src/schema.graphql; do
    sed 's/: */:      /' "$app/$name" >"$app/${name%.*}2.${name##*.}"
    expect_fail leaf format "${name%.*}2.${name##*.}"
  done
  plant src/Page.vue '<script>' 'var a = 1;' '</script>'
  plant src/notes.txt 'plain text'
  for name in src/Page.vue src/notes.txt; do
    expect_fail leaf lint "$name"
    grep -qE "^$name: no (formatter or )?linter" "${LAST_LOG}" || die "$lang lint passed $name, which no tool lints"
  done
}

section_data_folders() {
  local repo app name data
  committed_app
  data=(public/feed.json public/deep/theme.min.css "public/two words.jsonc" e2e/fixtures/users.json e2e/fixtures/page.html
    public/charts/chart.min.js)
  for name in public/feed.json "public/two words.jsonc" e2e/fixtures/users.json; do
    plant "$name" '{"a":1,   "b":[1,2]}'
  done
  plant public/deep/theme.min.css 'a{color:red}b{color:red;color:blue!important}'
  plant e2e/fixtures/page.html '<html><body><img src=a.png></body></html>'
  plant public/charts/chart.min.js '!function(){var t=window,unused=1;t.chart=function(){return arguments}}();'
  expect_fail leaf lint public/charts/chart.min.js
  expect_fail leaf format public/charts/chart.min.js
  printf '%s\n' "$lang/public/charts/** linguist-vendored" "$lang/src/** linguist-vendored" >>"$repo/.gitattributes"
  mkdir "$WORK/data.keep"
  for name in "${data[@]}"; do
    cp "$app/$name" "$WORK/data.keep/${name##*/}"
  done
  expect_ok leaf lint
  expect_ok leaf format --fix
  for name in "${data[@]}"; do
    cmp -s "$app/$name" "$WORK/data.keep/${name##*/}" || die "$lang bin/format rewrote $name, which is data"
  done
  for name in public/app.js src/own.js e2e/fixtures/make.js; do
    plant "$name" 'const unused =    1;'
    expect_fail leaf lint "$name"
    grep -qi "unused" "${LAST_LOG}" || die "$lang lint read $name as data"
    expect_fail leaf format "$name"
    rm "$app/$name"
  done
  plant public/app.js 'export const size = 1;'
  plant e2e/fixtures/make.js 'export const size = 1;'
  expect_ok leaf format public/app.js e2e/fixtures/make.js
  plant src/feed.json '{"a":1,   "b":[1,2]}'
  expect_fail leaf format src/feed.json
}

run_sections lockfile plain_files data_folders
run_tests test_gated test_data_files
