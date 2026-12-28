#!/usr/bin/env bash

load seeds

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
