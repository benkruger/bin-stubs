#!/usr/bin/env bash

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
  cp "$app/package-lock.json" "$app/npm-shrinkwrap.json"
  passes_checks "$app" "$lang" package-lock.json npm-shrinkwrap.json
  expect_ok leaf "$app" "$lang" format npm-shrinkwrap.json
  cmp -s "$app/package-lock.json" "$app/npm-shrinkwrap.json" || die "$lang bin/format rewrote a lockfile npm writes"
  rm "$app/npm-shrinkwrap.json"
  cp "$app/package-lock.json" "$WORK/lock.keep"
  jq '.name = "renamed"' "$WORK/lock.keep" >"$app/package-lock.json"
  expect_ok leaf "$app" "$lang" ci --changed
  mv "$WORK/lock.keep" "$app/package-lock.json"
}

plain_files() {
  local app="$1" lang="$2" name
  mkdir -p "$app/docs" "$app/db" "$app/src/assets" "$app/.github/workflows" "$app/tests/__snapshots__" "$app/.husky" "$app/patches"
  for name in LICENSE LICENSE-MIT .npmrc .dockerignore .env.example .env.production Makefile CODEOWNERS docs/robots.txt \
    db/init.sql netlify.toml tests/__snapshots__/add.test.js.snap .vercelignore .gcloudignore .tool-versions .python-version \
    .gitmodules CHANGELOG AUTHORS nginx.conf Caddyfile docs/ads.txt db/rows.csv; do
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

jsx_scripts() {
  local app="$1" ext biome="$1/node_modules/.bin/biome"
  mkdir "$app/src/my pages"
  printf '%s\n' 'export function App({ name }) {' '  return <p className="hi">Hello {name}</p>;' '}' |
    tee "$app/src/App.js" "$app/src/my pages/Home.js" >"$app/src/View.js"
  expect_ok leaf "$app" javascript build --all
  expect_ok leaf "$app" javascript build src/App.js
  cp -P "$biome" "$WORK/biome.keep"
  rm "$biome"
  printf '%s\n' '#!/usr/bin/env bash' "echo started >>\"$WORK/biome.starts\"" \
    "exec \"\${BASH_SOURCE[0]%/*}/../@biomejs/biome/bin/biome\" \"\$@\"" >"$biome"
  chmod +x "$biome"
  : >"$WORK/biome.starts"
  expect_ok leaf "$app" javascript build --all
  mv "$WORK/biome.keep" "$biome"
  assert_eq "$(wc -l <"$WORK/biome.starts" | tr -d ' ')" 1 "how often bin/build starts Biome for three files of JSX"
  rm -r "$app/src/my pages" "$app/src/View.js"
  printf '%s\n' 'export function App() {' '  return <p>Hello</p;' '}' >"$app/src/App.js"
  expect_fail leaf "$app" javascript build --all
  grep -q "src/App.js:2" "${LAST_LOG}" || die "javascript build passed broken JSX"
  rm "$app/src/App.js"
  for ext in js mjs cjs; do
    printf 'const pattern = /(/;\n' >"$app/src/pattern.$ext"
    expect_fail leaf "$app" javascript build --all
    grep -q "Unterminated group" "${LAST_LOG}" || die "javascript build passed a .$ext file Node cannot parse"
    rm "$app/src/pattern.$ext"
  done
}

incremental_configs() {
  local app="$1" lang="$2" settings left
  cp "$app/tsconfig.json" "$WORK/incremental.keep"
  for settings in '{ incremental: true }' '{ composite: true }' \
    '{ composite: true, incremental: true, tsBuildInfoFile: "./cache/app.tsbuildinfo" }'; do
    jq ".compilerOptions += $settings" "$WORK/incremental.keep" >"$app/tsconfig.json"
    expect_ok leaf "$app" "$lang" build
    left="$(find "$app" -name node_modules -prune -o -name '*.tsbuildinfo' -print)"
    [ -z "$left" ] || die "$lang build with $settings left $left in the app"
    printf 'export const typed: number = "text";\n' >"$app/src/typed.ts"
    expect_fail leaf "$app" "$lang" build
    grep -q "src/typed.ts.*not assignable to type 'number'" "${LAST_LOG}" || die "$lang build with $settings let a type error through"
    rm "$app/src/typed.ts"
  done
  [ "$lang" != typescript ] || composite_configs "$app"
  mv "$WORK/incremental.keep" "$app/tsconfig.json"
}

composite_configs() {
  local app="$1" settings before
  for settings in 'declarationMap: true' 'emitDeclarationOnly: true' 'isolatedDeclarations: true' 'declarationDir: "./types"'; do
    jq "del(.compilerOptions.noEmit) | .compilerOptions += { composite: true, $settings }" "$WORK/incremental.keep" >"$app/tsconfig.json"
    before="$(git -C "$app" status --porcelain -uall)"
    expect_ok leaf "$app" typescript build
    assert_eq "$(git -C "$app" status --porcelain -uall)" "$before" "what typescript build with composite and $settings leaves in the app"
  done
  printf '%s\n' 'export const Counter = class {' '  private count = 0;' '  next(): number {' '    this.count += 1;' \
    '    return this.count;' '  }' '};' >"$app/src/counter.ts"
  expect_fail leaf "$app" typescript build
  grep -q "error TS4094" "${LAST_LOG}" || die "typescript build passed a declaration composite cannot write"
  rm "$app/src/counter.ts"
}

section_node_files() {
  local app
  committed_app
  npm_lockfiles "$app" "$lang"
  plain_files "$app" "$lang"
  data_folders "$app" "$lang"
}
