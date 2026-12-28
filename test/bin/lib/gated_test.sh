#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language seeds

gated_kind() {
  bash -c '. "$1"; cd "$2"; shift 2
    for path in "$@"; do
      if is_ungated "$path"; then echo "$path ungated"; elif is_bash_script "$path"; then echo "$path bash"; else echo "$path gated"; fi
    done' _ "$BIN_STUBS/bin/lib/gated.sh" "$@"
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
    _ "$BIN_STUBS/bin/lib/gated.sh" "$@"
}

test_data_files() {
  say "bin/lint counts a binary file, a plain file no tool reads and what sits in public/ or e2e/fixtures/ as data, and no source as data"
  local dir="$WORK/data" name
  mkdir -p "$dir/public" "$dir/e2e/fixtures" "$dir/src" "$dir/tests"
  for name in public/robots.txt e2e/fixtures/a.csv public/app.js src/notes.txt tests/copy-list LICENSE .env.example src/a.svg \
    public/a.json e2e/fixtures/a.css src/a.json; do
    printf 'text\n' >"$dir/$name"
  done
  : >"$dir/src/empty"
  printf '\000\001' >"$dir/src/logo.png"
  assert_eq "$(data_kind "$dir" public/robots.txt e2e/fixtures/a.csv src/logo.png public/app.js src/notes.txt src/empty \
    tests/copy-list LICENSE .env.example src/a.svg public/a.json e2e/fixtures/a.css src/a.json |
    tr '\n' ' ')" "public/robots.txt data e2e/fixtures/a.csv data src/logo.png data public/app.js code src/notes.txt code \
src/empty code tests/copy-list data LICENSE data .env.example data src/a.svg data public/a.json data \
e2e/fixtures/a.css data src/a.json code " "which files are data"
}

passes_checks() {
  local app="$1" lang="$2" path
  shift 2
  for path in "$@"; do
    expect_ok leaf "$app" "$lang" lint "$path"
    expect_ok leaf "$app" "$lang" format --check "$path"
  done
}

npm_lockfiles() {
  local app="$1" lang="$2"
  cp "$app/package-lock.json" "$WORK/lock.keep"
  passes_checks "$app" "$lang" package-lock.json
  expect_ok leaf "$app" "$lang" format package-lock.json
  cmp -s "$app/package-lock.json" "$WORK/lock.keep" || die "$lang bin/format rewrote a lockfile npm writes"
  jq '.name = "renamed"' "$WORK/lock.keep" >"$app/package-lock.json"
  expect_ok leaf "$app" "$lang" ci --changed
  mv "$WORK/lock.keep" "$app/package-lock.json"
}

plain_files() {
  local app="$1" lang="$2" name
  mkdir -p "$app/docs" "$app/db" "$app/src/assets" "$app/.github/workflows" "$app/tests/__snapshots__" "$app/.husky" "$app/patches"
  for name in LICENSE LICENSE-MIT .npmrc .dockerignore .env.example .env.production Makefile CODEOWNERS docs/robots.txt \
    db/init.sql netlify.toml tests/__snapshots__/add.test.js.snap .vercelignore .gcloudignore .tool-versions .python-version \
    .gitmodules CHANGELOG AUTHORS nginx.conf Caddyfile db/rows.csv; do
    printf 'plain text\n' >"$app/$name"
  done
  : >"$app/src/assets/.gitkeep"
  : >"$app/.nojekyll"
  printf 'npm test\n' >"$app/.husky/pre-commit"
  printf '%s\n' 'diff --git a/a.js b/a.js' '--- a/a.js' '+++ b/a.js' '@@ -1 +1 @@' '-a' '+b' >"$app/patches/left-pad+1.3.0.patch"
  printf 'FROM node:26\n' | tee "$app/Dockerfile" "$app/api.Dockerfile" >/dev/null
  printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"><path d="M0 0h1v1z"/></svg>\n' >"$app/src/assets/logo.svg"
  printf '%s\n' 'x-base: &base' '  restart: always' 'services:' '  web:' '    <<: *base' '    ports:' '      - "3000:3000"' \
    >"$app/docker-compose.yml"
  printf '%s\n' 'name: ci' 'on:' '  push:' '    branches: [main]' 'jobs:' '  test:' "    runs-on: \${{ matrix.os }}" '    steps:' \
    '      - run: |' '          npm ci' "          npm test -- --x=\"a: b\"" >"$app/.github/workflows/ci.yaml"
  cp "$app/docker-compose.yml" "$app/docs/two words.yml"
  printf '%s\n' "\$ink: red;" '' '.a {' "  color: \$ink;" '' '  .b {' '    color: blue;' '  }' '}' >"$app/src/theme.scss"
  printf '%s\n' '@ink: red;' '' '.a {' '  color: @ink;' '}' >"$app/src/old.less"
  printf '%s\n' 'type Query {' '  user(id: ID!): String' '}' >"$app/src/schema.graphql"
  printf '%s\n' '{' '  "name": "App"' '}' >"$app/site.webmanifest"
  expect_ok leaf "$app" "$lang" lint --all
  expect_ok leaf "$app" "$lang" format --check --all
  for name in docker-compose.yml src/theme.scss src/schema.graphql; do
    sed 's/: */:      /' "$app/$name" >"$app/${name%.*}2.${name##*.}"
    expect_fail leaf "$app" "$lang" format --check "${name%.*}2.${name##*.}"
    rm "$app/${name%.*}2.${name##*.}"
  done
  printf '%s\n' '<script>' 'var a = 1;' '</script>' >"$app/src/Page.vue"
  printf 'plain text\n' >"$app/src/notes.txt"
  for name in src/Page.vue src/notes.txt; do
    expect_fail leaf "$app" "$lang" lint "$name"
    grep -qE "^$name: no (formatter or )?linter" "${LAST_LOG}" || die "$lang lint passed $name, which no tool lints"
  done
  rm -r "$app/docs" "$app/db" "$app/.github" "$app/src/assets" "$app/tests/__snapshots__" "$app/.husky" "$app/patches"
  rm "$app"/{.vercelignore,.gcloudignore,.tool-versions,.python-version,.gitmodules,CHANGELOG,AUTHORS,nginx.conf,Caddyfile,.nojekyll}
  rm "$app"/{LICENSE,LICENSE-MIT,.npmrc,.dockerignore,.env.example,.env.production,Makefile,CODEOWNERS,netlify.toml,Dockerfile,api.Dockerfile} \
    "$app"/{docker-compose.yml,site.webmanifest} "$app"/src/{theme.scss,old.less,schema.graphql,Page.vue,notes.txt}
}

data_folders() {
  local app="$1" lang="$2" name data attributes="$1/../.gitattributes"
  data=(public/feed.json public/deep/theme.min.css "public/two words.jsonc" e2e/fixtures/users.json e2e/fixtures/page.html
    public/charts/chart.min.js)
  mkdir -p "$app/public/deep" "$app/public/charts" "$app/e2e/fixtures"
  for name in public/feed.json "public/two words.jsonc" e2e/fixtures/users.json; do
    printf '{"a":1,   "b":[1,2]}\n' >"$app/$name"
  done
  printf 'a{color:red}b{color:red;color:blue!important}' >"$app/public/deep/theme.min.css"
  printf '<html><body><img src=a.png></body></html>' >"$app/e2e/fixtures/page.html"
  printf '!function(){var t=window,unused=1;t.chart=function(){return arguments}}();' >"$app/public/charts/chart.min.js"
  expect_fail leaf "$app" "$lang" lint public/charts/chart.min.js
  expect_fail leaf "$app" "$lang" format --check public/charts/chart.min.js
  printf '%s\n' "$lang/public/charts/** linguist-vendored" "$lang/src/** linguist-vendored" >"$attributes"
  mkdir "$WORK/data.keep"
  for name in "${data[@]}"; do
    cp "$app/$name" "$WORK/data.keep/${name##*/}"
  done
  expect_ok leaf "$app" "$lang" lint --all
  expect_ok leaf "$app" "$lang" format --check --all
  expect_ok leaf "$app" "$lang" format --all
  for name in "${data[@]}"; do
    cmp -s "$app/$name" "$WORK/data.keep/${name##*/}" || die "$lang bin/format rewrote $name, which is data"
  done
  for name in public/app.js src/own.js e2e/fixtures/make.js; do
    printf 'const unused =    1;\n' >"$app/$name"
    expect_fail leaf "$app" "$lang" lint "$name"
    grep -qiE "unused" "${LAST_LOG}" || die "$lang lint read $name as data"
    expect_fail leaf "$app" "$lang" format --check "$name"
    rm "$app/$name"
  done
  printf 'export const size = 1;\n' | tee "$app/public/app.js" >"$app/e2e/fixtures/make.js"
  expect_ok leaf "$app" "$lang" format --check public/app.js e2e/fixtures/make.js
  printf '{"a":1,   "b":[1,2]}\n' >"$app/src/feed.json"
  expect_fail leaf "$app" "$lang" format --check src/feed.json
  rm -r "$app/public" "$app/e2e" "$app/src/feed.json" "$attributes" "$WORK/data.keep"
}

section_node_files() {
  local app
  committed_app
  npm_lockfiles "$app" "$lang"
  plain_files "$app" "$lang"
  data_folders "$app" "$lang"
}

language_sections typescript node_files
run_tests test_gated test_data_files
