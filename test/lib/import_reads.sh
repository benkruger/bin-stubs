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
  local repo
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
import "../../shared/plain";
EOF
  cat >"$repo/web/src/site.css" <<'EOF'
@import "../../shared/css/late.css";
@import "local.css";
@source "../../shared/ui";
@source "../../shared/every/*.css";
EOF
  printf 'export default { resolve: { alias: { "@conf": "../shared/conf" } } };\n' >"$repo/web/vite.config.js"
  mkdir -p "$repo"/shared/{plain,css,ui,every,conf}
  printf 'export const one = 1;\n' | tee "$repo"/shared/{plain/index,conf/one}.js >/dev/null
  printf 'p { top: 0 }\n' | tee "$repo"/shared/{ui/one,every/one}.css >/dev/null
  reruns "$repo/web" javascript "$repo"/shared/{plain/index,conf/one}.js "$repo"/shared/{css/late,ui/one,every/one}.css
  printf 'const old = require("../../shared/old");\nmodule.exports = old;\n' >"$repo/web/src/old.cjs"
  reruns "$repo/web" javascript "$repo"/shared/{price.js,deep.js,pack/package.json,pack/entry.js,old.cjs} -- \
    "$repo/shared/unread.js"
  printf 'import "../../shared/late.js";\n' >"$repo/web/src/late.js"
  reruns "$repo/web" javascript "$repo/shared/late.js"
  printf '# Docs\n' >"$repo/README.md"
  printf '{ "name": "root" }\n' >"$repo/package.json"
  mkdir -p "$repo/src"
  printf 'import doc from "../README.md?raw";\nimport "../web/src/clean.js";\nexport default doc;\n' >"$repo/src/doc.js"
  export ROOT_APP=1
  reruns "$repo" javascript "$repo/README.md" "$repo/web/src/clean.js" -- "$repo/web/src/old.cjs"
  unset ROOT_APP
  printf 'export const late = 1;\n' | tee "$repo/shared/spread.js" "$repo/shared/typed.ts" >/dev/null
  skips "$repo/web" javascript "$repo/shared/spread.js"
  cat >"$repo/web/src/broken.js" <<'EOF'
import "../../shared/spread.js";
import "../../shared/none.js";
const broken = ;
EOF
  printf 'import { one } from "../../shared/typed";\nexport const all = (one: string): string => one;\n' >"$repo/web/src/server.ts"
  printf 'import "../../shared/view";\nexport const View = () => <b>one</b>;\n' >"$repo/web/src/View.jsx"
  reruns "$repo/web" javascript "$repo"/shared/{spread.js,typed.ts,view.jsx} -- "$repo/shared/unread.js"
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
  let kind: import("../../shared/kinds").Kind | undefined;
</script>

<p>{shown}</p>
{#await import("../../shared/deep.js") then deep}{deep.one}{/await}

<style lang="scss">
  $wide: 1px;
  p { b { width: $wide } }
</style>
EOF
  printf 'export type Kind = 1;\n' >"$repo/shared/kinds.ts"
  reruns "$repo/sv" svelte "$repo"/shared/{rate.ts,types.ts,kinds.ts,deep.js} -- "$repo/shared/unread.js"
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
  reruns "$repo/ts" typescript "$repo"/shared/{view.jsx,deep.js}
  printf 'import "../../shared/more/one.js";\nconst broken = ;\n' >"$repo/js/src/broken.jsx"
  reruns "$repo/js" javascript "$repo"/shared/{view.jsx,more/one.js}
  printf 'declare function gtag(...args: unknown[]): void;\n' >"$repo/ts/globals.d.ts"
  printf 'declare const named: 1;\n' >"$repo/shared/named.d.ts"
  printf '/// <reference path="../../shared/named.d.ts" />\nimport type { One } from "../../shared/typed";\ndeclare global { interface Window { one: One } }\n' >"$repo/ts/src/more.d.ts"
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
    reruns "$repo/ts" "$lang" "$repo"/shared/{typed.ts,named.d.ts,set/one.js,more/one.js} -- "$repo/shared/unread.js"
  done
  printf '<script>\n  import "../../shared/pack";\n  const broken = ;\n</script>\n' >"$repo/sv/src/Broken.svelte"
  reruns "$repo/sv" svelte "$repo/shared/pack/entry.js" -- "$repo/shared/unread.js"
}
