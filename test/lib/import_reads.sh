#!/usr/bin/env bash

shared_modules() {
  local shared="$1"
  mkdir -p "$shared/pack" "$shared/set" "$shared/more"
  printf 'export { rate } from "./deep.js";\n' >"$shared/price.js"
  printf 'module.exports = 1;\n' >"$shared/old.cjs"
  printf '{ "main": "entry.js" }\n' >"$shared/pack/package.json"
  printf 'export const one = 1;\n' | tee "$shared/deep.js" "$shared/set/one.js" "$shared/more/one.js" "$shared/pack/entry.js" \
    "$shared/unread.js" "$shared/view.jsx" "$shared/types.ts" "$shared/rate.ts" >/dev/null
}

test_imports_javascript() {
  say "a JavaScript app's hash covers the files outside it that its code imports, and no other"
  local repo file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  shared_modules "$repo/shared"
  mkdir -p "$repo/web/src"
  printf '{ "name": "web", "type": "module" }\n' >"$repo/web/package.json"
  cat >"$repo/web/src/clean.js" <<'EOF'
import fs from "node:fs";
import none from "not-installed";
import { goto } from "$app/navigation";
import virtual from "virtual:pwa";
import "./generated.js";
import "../global.css";
// import "../../shared/unread.js";
export const text = 'import "../../shared/unread.js"';
export const load = (path) => import(path);
EOF
  skips "$repo/web" javascript "$repo/shared/unread.js"
  cat >"$repo/web/src/reads.js" <<'EOF'
import { rate } from "../../shared/price.js";
import "../../shared/pack";
export const load = (name) => import(`../../shared/set/${name}.js`);
export const all = import.meta.glob(["../../shared/more/*.js", "!../../shared/more/two.js"]);
EOF
  printf 'const old = require("../../shared/old");\nmodule.exports = old;\n' >"$repo/web/src/old.cjs"
  for file in price.js deep.js pack/package.json pack/entry.js set/one.js more/one.js old.cjs; do
    reruns "$repo/web" javascript "$repo/shared/$file"
  done
  skips "$repo/web" javascript "$repo/shared/unread.js"
  printf 'import "../../shared/late.js";\n' >"$repo/web/src/late.js"
  reruns "$repo/web" javascript "$repo/shared/late.js"
  printf '# Docs\n' >"$repo/README.md"
  printf '{ "name": "root" }\n' >"$repo/package.json"
  mkdir -p "$repo/src"
  printf 'import doc from "../README.md?raw";\nimport "../web/src/clean.js";\nexport default doc;\n' >"$repo/src/doc.js"
  export ROOT_APP=1
  reruns "$repo" javascript "$repo/README.md"
  reruns "$repo" javascript "$repo/web/src/clean.js"
  skips "$repo" javascript "$repo/web/src/old.cjs"
  unset ROOT_APP
  printf 'export const late = 1;\n' | tee "$repo/shared/spread.js" "$repo/shared/set/two.js" "$repo/shared/typed.ts" >/dev/null
  skips "$repo/web" javascript "$repo/shared/spread.js"
  printf 'import "../../shared/spread.js";\nimport "../../shared/none.js";\nconst broken = ;\n' >"$repo/web/src/broken.js"
  printf 'import { one } from "../../shared/typed";\nexport const all = (one: string): string => one;\n' >"$repo/web/src/server.ts"
  printf 'import "../../shared/view";\nexport const View = () => <b>one</b>;\n' >"$repo/web/src/View.jsx"
  for file in spread.js typed.ts view.jsx; do
    reruns "$repo/web" javascript "$repo/shared/$file"
  done
  skips "$repo/web" javascript "$repo/shared/unread.js"
}

test_imports_quoted() {
  say "a file outside the app that a quoted relative path leads to is in its hash, and one git ignores is not"
  local repo lang file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  shared_modules "$repo/shared"
  mkdir -p "$repo/shared/theme" "$repo/logs" "$repo/dist"
  printf 'export const one = 1;\n' | tee "$repo/shared/setup.js" "$repo/shared/worker.js" "$repo/shared/theme/one.js" \
    "$repo/logs/out.js" "$repo/dist/one.js" "$repo/shared/prettier.js" "$repo/shared/late.js" >/dev/null
  printf '%s\n' logs/ dist/ >>"$repo/.gitignore"
  for lang in javascript svelte typescript; do
    mkdir -p "$repo/$lang/src" "$repo/$lang/node_modules/.bin" "$repo/$lang/config"
    printf '%s\n' '#!/usr/bin/env bash' >"$repo/$lang/node_modules/.bin/tsc"
    chmod +x "$repo/$lang/node_modules/.bin/tsc"
    printf '{ "name": "app" }\n' >"$repo/$lang/package.json"
    cat >"$repo/$lang/src/one.js" <<'EOF'
// "../../shared/setup.js"
export const up = "../../";
export const theme = "../../shared/theme";
export const out = new URL("../../logs/out.js", import.meta.url);
EOF
    for file in shared/setup.js shared/theme/one.js logs/out.js; do
      skips "$repo/$lang" "$lang" "$repo/$file"
    done
    printf 'export const at = new URL("../../shared/worker.js", import.meta.url);\n' >"$repo/$lang/src/two.js"
    cat >"$repo/$lang/config/vitest.config.js" <<'EOF'
const alias = { "@theme": "../../shared/theme" };
export default { root: "..", resolve: { alias }, build: { outDir: "../../dist" }, test: { setupFiles: ["../shared/setup.js"] } };
EOF
    for file in setup.js worker.js theme/one.js; do
      reruns "$repo/$lang" "$lang" "$repo/shared/$file"
    done
    for file in shared/unread.js logs/out.js dist/one.js; do
      skips "$repo/$lang" "$lang" "$repo/$file"
    done
    [ "$lang" != javascript ] || continue
    printf '{ "name": "app", "prettier": "../shared/prettier.js" }\n' >"$repo/$lang/package.json"
    reruns "$repo/$lang" "$lang" "$repo/shared/prettier.js"
    printf '{ "name": "app" }\n' >"$repo/$lang/package.json"
    skips "$repo/$lang" "$lang" "$repo/shared/prettier.js"
    printf '"../shared/prettier.js"\n' >"$repo/$lang/.prettierrc"
    reruns "$repo/$lang" "$lang" "$repo/shared/prettier.js"
  done
}

test_imports_styles() {
  say "a stylesheet's relative imports and Tailwind sources from outside the app are in its hash, and no other"
  local repo lang file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  mkdir -p "$repo/shared/ui" "$repo/shared/parts" "$repo/dist" "$WORK/apart"
  printf 'one\n' >"$WORK/apart/one.html"
  printf '9\n' >"$repo/shared/ui/.ci-timeout"
  mkdir -p "$repo/shared/parts/more" "$repo/module"
  git init -q -b main "$repo/module/deep"
  printf 'one\n' | tee "$repo/module/deep/one.html" "$repo/module/deep/two.txt" >/dev/null
  printf 'import "../named.js";\n' >"$repo/shared/ui/uses.js"
  printf 'import "./plugged.js";\n' >"$repo/shared/plug.js"
  printf 'export const one = 1;\n' | tee "$repo/shared/named.js" "$repo/shared/plugged.js" "$repo/shared/parts/more/one.js" >/dev/null
  printf 'dist/\n' >>"$repo/.gitignore"
  printf 'p { top: 0 }\n' | tee "$repo/shared/deep.css" "$repo/shared/_part.scss" "$repo/shared/bare.css" "$repo/shared/late.css" \
    "$repo/shared/unread.css" "$repo/dist/made.css" "$repo/shared/block.css" >/dev/null
  printf '@import "./deep.css";\n@import url(bare.css);\n@import "none.css";\n' >"$repo/shared/theme.css"
  printf 'one\n' | tee "$repo/shared/ui/one.html" "$repo/shared/parts/one.js" "$repo/shared/parts/two.html" "$repo/shared/mark.svg" >/dev/null
  for lang in javascript svelte typescript; do
    mkdir -p "$repo/$lang/src" "$repo/$lang/node_modules/.bin"
    printf '%s\n' '#!/usr/bin/env bash' >"$repo/$lang/node_modules/.bin/tsc"
    chmod +x "$repo/$lang/node_modules/.bin/tsc"
    printf '{ "name": "app" }\n' >"$repo/$lang/package.json"
    printf '/* @import "../../shared/unread.css"; */\n@import "tailwindcss";\n@import "./own.css";\n@import url("https://one.example/a.css");\n' \
      >"$repo/$lang/src/app.css"
    skips "$repo/$lang" "$lang" "$repo/shared/unread.css"
    cat >>"$repo/$lang/src/app.css" <<'EOF'
@import "../../shared/theme.css" layer(base);
@source "../../shared/ui";
@source "../../shared/parts/**/*.js";
@source not "../../shared/unread.css";
@source "../../dist";
@plugin "../../shared/plug.js";
@source "../../module/**/*.html";
a { background: url(../../shared/mark.svg) }
EOF
    reruns "$repo/$lang" "$lang" "$repo/module/deep/one.html"
    skips "$repo/$lang" "$lang" "$repo/module/deep/two.txt"
    printf '@use "../../shared/part";\n' >"$repo/$lang/src/own.scss"
    printf 'b { background: url("data:image/png;base64,%02000d") }\n' 0 >>"$repo/shared/theme.css"
    skips "$repo/$lang" "$lang" "$repo/shared/unread.css"
    printf '@source "../../../apart";\n@source "../../../apart/**/*.html";\n' >>"$repo/$lang/src/app.css"
    skips "$repo/$lang" "$lang" "$WORK/apart/one.html"
    cat >"$repo/$lang/src/load.js" <<'EOF'
export const load = (name) => import(`../../../apart/${name}.js`);
EOF
    skips "$repo/$lang" "$lang" "$WORK/apart/one.html"
    printf 'export default { resolve: { alias: { "@apart": "../../apart" } } };\n' >"$repo/$lang/vite.config.js"
    skips "$repo/$lang" "$lang" "$WORK/apart/one.html"
    for file in theme.css deep.css bare.css ui/one.html parts/one.js parts/more/one.js mark.svg _part.scss plug.js plugged.js; do
      reruns "$repo/$lang" "$lang" "$repo/shared/$file"
    done
    for file in shared/unread.css dist/made.css shared/ui/.ci-timeout shared/parts/two.html shared/named.js; do
      skips "$repo/$lang" "$lang" "$repo/$file"
    done
  done
  printf '<p>one</p>\n<style>\n  @import "../../shared/block.css";\n</style>\n' >"$repo/svelte/src/One.svelte"
  reruns "$repo/svelte" svelte "$repo/shared/block.css"
  skips "$repo/svelte" svelte "$repo/shared/unread.css"
}

test_imports_compiled() {
  say "a Svelte, TypeScript or JSX file's imports from outside the app are in its hash"
  local repo modules lang file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  shared_modules "$repo/shared"
  seed_svelte "$repo/sv"
  expect_ok leaf "$repo/sv" svelte dependencies
  modules="$repo/sv/node_modules"
  printf 'import type { One } from "./types";\nexport const rate: One = 1;\n' >"$repo/shared/rate.ts"
  cat >"$repo/sv/src/Uses.svelte" <<'EOF'
<script lang="ts">
  import { rate } from "../../shared/rate";
  let shown: number = rate;
</script>

<p>{shown}</p>
{#await import("../../shared/deep.js") then deep}{deep.one}{/await}

<style lang="scss">
  $wide: 1px;
  p { b { width: $wide } }
</style>
EOF
  for file in rate.ts types.ts deep.js; do
    reruns "$repo/sv" svelte "$repo/shared/$file"
  done
  skips "$repo/sv" svelte "$repo/shared/unread.js"
  printf '{ "include": ["src/**/*.svelte"] }\n' >"$repo/sv/tsconfig.json"
  reruns "$repo/sv" svelte "$repo/shared/rate.ts"
  mkdir -p "$repo/ts/src" "$repo/js/src" "$repo/js/node_modules/@oxc-project" "$repo/js/node_modules/@rolldown"
  ln -s "$modules" "$repo/ts/node_modules"
  for file in rolldown @oxc-project/types @rolldown/pluginutils; do
    [ ! -e "$modules/$file" ] || ln -s "$modules/$file" "$repo/js/node_modules/$file"
  done
  for lang in ts js; do
    printf '{ "name": "%s" }\n' "$lang" >"$repo/$lang/package.json"
  done
  printf '{ "include": ["src"] }\n' >"$repo/ts/tsconfig.json"
  printf 'import "../../shared/view";\nexport const View = () => <b>one</b>;\n' |
    tee "$repo/ts/src/view.tsx" "$repo/js/src/view.jsx" >/dev/null
  printf 'import "../shared/deep.js";\nexport default {};\n' >"$repo/ts/vite.config.ts"
  reruns "$repo/ts" typescript "$repo/shared/view.jsx"
  reruns "$repo/ts" typescript "$repo/shared/deep.js"
  reruns "$repo/js" javascript "$repo/shared/view.jsx"
  printf 'declare function gtag(...args: unknown[]): void;\n' >"$repo/ts/globals.d.ts"
  printf 'import type { One } from "../../shared/typed";\ndeclare global { interface Window { one: One } }\n' >"$repo/ts/src/more.d.ts"
  printf 'export type One = 1;\n' >"$repo/shared/typed.ts"
  cat >"$repo/ts/src/prices.ts" <<'EOF'
import { one } from "../../shared/set/one.js";
const kept = (): ClassDecorator => () => undefined;
const given = (): ParameterDecorator => () => undefined;

@kept()
export class Prices {
  constructor(@given() readonly rate: typeof one) {}
}
EOF
  mkdir -p "$repo/ts/fixtures"
  printf 'import "../../shared/more/one.js";\nconst broken = ;\n' >"$repo/ts/fixtures/broken.ts"
  for lang in typescript svelte; do
    for file in typed.ts set/one.js more/one.js; do
      reruns "$repo/ts" "$lang" "$repo/shared/$file"
    done
    skips "$repo/ts" "$lang" "$repo/shared/unread.js"
  done
  mkdir -p "$repo/shared/lib" "$repo/sv/set"
  printf 'export const one = 1;\n' | tee "$repo/shared/lib/one.ts" "$repo/shared/lib/deep.ts" "$repo/shared/lib/unread.ts" >/dev/null
  printf '<script lang="ts">\n  import { one } from "@lib/deep";\n</script>\n\n<p>{one}</p>\n' >"$repo/shared/lib/Card.svelte"
  printf '%s\n' '<script lang="ts">' '  import { one } from "@lib/one";' '  import Card from "@lib/Card.svelte";' '  import "none";' \
    '</script>' '' '<Card />{one}' >"$repo/sv/src/Alias.svelte"
  printf '{ "compilerOptions": { "paths": { "@lib/*": ["../src/*"] } } }\n' >"$repo/sv/set/base.json"
  printf '{ "extends": "./set/base.json", "include": ["src/**/*.svelte"] }\n' >"$repo/sv/tsconfig.json"
  skips "$repo/sv" svelte "$repo/shared/lib/one.ts"
  printf '{ "compilerOptions": { "paths": { "@lib/*": ["../../shared/lib/*"] } } }\n' >"$repo/sv/set/base.json"
  for file in one.ts Card.svelte deep.ts; do
    reruns "$repo/sv" svelte "$repo/shared/lib/$file"
  done
  skips "$repo/sv" svelte "$repo/shared/lib/unread.ts"
  mkdir -p "$repo/base/src" "$repo/base/node_modules/typescript" "$repo/base/node_modules/.bin"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/base/node_modules/.bin/tsc"
  chmod +x "$repo/base/node_modules/.bin/tsc"
  cat >"$repo/base/node_modules/typescript/index.js" <<EOF
const { appendFileSync } = require("node:fs");
const real = require("$modules/typescript");
appendFileSync("$WORK/ts-used", "loaded\n");
const transpileModule = (...given) => {
  appendFileSync("$WORK/ts-used", "compiled\n");
  return real.transpileModule(...given);
};
module.exports = { ...real, transpileModule };
EOF
  printf '{ "name": "base" }\n' >"$repo/base/package.json"
  printf '{ "compilerOptions": { "strict": true } }\n' >"$repo/tsconfig.base.json"
  printf 'import { one } from "@lib/one";\nexport const base = one;\n' >"$repo/base/src/one.ts"
  printf 'import "@lib/deep";\n' >"$repo/base/src/plain.js"
  printf '{ "extends": "../tsconfig.base.json", "compilerOptions": { "paths": { "@lib/*": ["./src/*"] } } }\n' >"$repo/base/tsconfig.json"
  : >"$WORK/ts-used"
  for lang in typescript javascript; do
    skips "$repo/base" "$lang" "$repo/shared/lib/one.ts"
  done
  assert_eq "$(cat "$WORK/ts-used")" "" "TypeScript's part in the hash of an app whose aliases stay inside it"
  printf '{ "extends": ["../tsconfig.base.json"], "include": ["src"] }\n' >"$repo/base/tsconfig.json"
  printf '{ "compilerOptions": { "paths": { "@lib/*": ["./shared/lib/*"] } } }\n' >"$repo/tsconfig.base.json"
  for lang in typescript javascript; do
    for file in one.ts deep.ts; do
      reruns "$repo/base" "$lang" "$repo/shared/lib/$file"
    done
    skips "$repo/base" "$lang" "$repo/shared/lib/unread.ts"
  done
  assert_eq "$(grep -c compiled "$WORK/ts-used" || true)" 0 "files compiled only to find their aliases"
  printf 'import { one } from "shared/lib/one";\nexport const base = one;\n' >"$repo/base/src/one.ts"
  printf '{ "compilerOptions": { "baseUrl": ".." } }\n' >"$repo/base/tsconfig.json"
  reruns "$repo/base" typescript "$repo/shared/lib/one.ts"
  skips "$repo/base" typescript "$repo/shared/lib/unread.ts"
  printf '<script>\n  import "../../shared/pack";\n  const broken = ;\n</script>\n' >"$repo/sv/src/Broken.svelte"
  reruns "$repo/sv" svelte "$repo/shared/pack/entry.js"
  skips "$repo/sv" svelte "$repo/shared/unread.js"
}
