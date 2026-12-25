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
export const load = (name) => import(`../../shared/set/${name}.js`);
export const all = import.meta.glob(["../../shared/more/*.js", "!../../shared/more/two.js"]);
import "../../shared/plain";
export const plus = (name) => import("../../shared/plus/" + name + ".js");
export const page = (name) => import(`../../shared/pages/page-${name}.js`);
export const globbed = import.meta.glob("../../shared/globbed/*.js");
EOF
  cat >"$repo/web/src/site.css" <<'EOF'
@import "../../shared/css/late.css";
@import "local.css";
@source "../../shared/ui";
@source "../../shared/every/*.css";
@source "../../shared/some/a*.css";
EOF
  printf 'export default { resolve: { alias: { "@conf": "../shared/conf" } } };\n' >"$repo/web/vite.config.js"
  mkdir -p "$repo"/shared/{plain,plus,pages,globbed/nested,css,ui,every,some,conf}
  git init -q "$repo/shared/globbed/nested"
  printf 'export const one = 1;\n' | tee "$repo"/shared/{plain/index,plus/one,pages/page-one,globbed/one,globbed/nested/one,conf/one}.js >/dev/null
  printf 'p { top: 0 }\n' | tee "$repo"/shared/{ui/one,every/one,some/a1,some/b1}.css >/dev/null
  reruns "$repo/web" javascript \
    "$repo"/shared/{plain/index,plus/one,pages/page-one,globbed/one,globbed/nested/one,conf/one}.js \
    "$repo"/shared/{css/late,ui/one,every/one,some/a1}.css -- "$repo/shared/some/b1.css"
  printf 'const old = require("../../shared/old");\nmodule.exports = old;\n' >"$repo/web/src/old.cjs"
  reruns "$repo/web" javascript "$repo"/shared/{price.js,deep.js,pack/package.json,pack/entry.js,set/one.js,more/one.js,old.cjs} -- \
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
  printf 'export const late = 1;\n' | tee "$repo/shared/spread.js" "$repo/shared/set/two.js" "$repo/shared/typed.ts" >/dev/null
  skips "$repo/web" javascript "$repo/shared/spread.js"
  mkdir "$repo/shared/guess"
  printf 'export const one = 1;\n' >"$repo/shared/guess/one.js"
  cat >"$repo/web/src/broken.js" <<'EOF'
import "../../shared/spread.js";
import "../../shared/none.js";
const guess = (name) => import(`../../shared/guess/${name}.js`);
const any = (name) => import(`../../${name}.js`);
const broken = ;
EOF
  printf 'import { one } from "../../shared/typed";\nexport const all = (one: string): string => one;\n' >"$repo/web/src/server.ts"
  printf 'import "../../shared/view";\nexport const View = () => <b>one</b>;\n' >"$repo/web/src/View.jsx"
  reruns "$repo/web" javascript "$repo"/shared/{spread.js,guess/one.js,typed.ts,view.jsx} -- "$repo/shared/unread.js"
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
  mkdir -p "$repo/shared/lib" "$repo/sv/set"
  printf 'export const one = 1;\n' | tee "$repo/shared/lib/one.ts" "$repo/shared/lib/deep.ts" "$repo/shared/lib/unread.ts" >/dev/null
  printf '<script lang="ts">\n  import { one } from "@lib/deep";\n</script>\n\n<p>{one}</p>\n' >"$repo/shared/lib/Card.svelte"
  printf '%s\n' '<script lang="ts">' '  import { one } from "@lib/one";' '  import Card from "@lib/Card.svelte";' '  import "none";' \
    '</script>' '' '<Card />{one}' >"$repo/sv/src/Alias.svelte"
  printf '{ "compilerOptions": { "paths": { "@lib/*": ["../src/*"] } } }\n' >"$repo/sv/set/base.json"
  printf '{ "extends": "./set/base.json", "include": ["src/**/*.svelte"] }\n' >"$repo/sv/tsconfig.json"
  skips "$repo/sv" svelte "$repo/shared/lib/one.ts"
  printf '{ "compilerOptions": { "paths": { "@lib/*": ["../../shared/lib/*"] } } }\n' >"$repo/sv/set/base.json"
  reruns "$repo/sv" svelte "$repo"/shared/lib/{one.ts,Card.svelte,deep.ts} -- "$repo/shared/lib/unread.ts"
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
    reruns "$repo/base" "$lang" "$repo"/shared/lib/{one,deep}.ts -- "$repo/shared/lib/unread.ts"
  done
  assert_eq "$(grep -c compiled "$WORK/ts-used" || true)" 0 "files compiled only to find their aliases"
  printf 'import { one } from "shared/lib/one";\nexport const base = one;\n' >"$repo/base/src/one.ts"
  printf '{ "compilerOptions": { "baseUrl": ".." } }\n' >"$repo/base/tsconfig.json"
  reruns "$repo/base" typescript "$repo/shared/lib/one.ts" -- "$repo/shared/lib/unread.ts"
  printf '<script>\n  import "../../shared/pack";\n  const broken = ;\n</script>\n' >"$repo/sv/src/Broken.svelte"
  reruns "$repo/sv" svelte "$repo/shared/pack/entry.js" -- "$repo/shared/unread.js"
}
