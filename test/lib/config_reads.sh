#!/usr/bin/env bash

test_config_chains() {
  say "an app's hash covers the shared configs its own configs extend or import, and no other"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  mkdir -p "$repo/shared" "$repo/web/src" "$repo/web/node_modules/pack" "$repo/py/tools" "$repo/ts"
  printf '{ "name": "web" }\n' | tee "$repo/web/package.json" "$repo/ts/package.json" >/dev/null
  printf '{ "formatter": {} }\n' | tee "$repo/shared/biome.json" "$repo/shared/unread.json" \
    "$repo/web/node_modules/pack/biome.json" >/dev/null
  printf '{ "formatter": {} }\n' >"$repo/web/biome.json"
  skips "$repo/web" javascript "$repo/shared/biome.json"
  printf '{ "extends": ["../shared/base.jsonc", "pack/biome.json"] }\n' >"$repo/web/biome.json"
  printf '{ // one\n "extends": ["./biome.json"] }\n' >"$repo/shared/base.jsonc"
  reruns "$repo/web" javascript "$repo"/shared/{base.jsonc,biome.json} -- "$repo/shared/unread.json"
  printf '{}\n' >"$repo/web/biome.json"
  printf '{ "extends": ["./shared/biome.json"] }\n' >"$repo/biome.json"
  reruns "$repo/web" javascript "$repo/shared/biome.json"
  printf '{ "name": "web", "prettier": "../shared/prettier.json" }\n' >"$repo/web/package.json"
  printf '"../../shared/deep.json"\n' >"$repo/web/src/.prettierrc"
  printf '{ "semi": false }\n' | tee "$repo/shared/prettier.json" "$repo/shared/deep.json" >/dev/null
  reruns "$repo/web" javascript "$repo"/shared/{prettier,deep}.json -- "$repo/shared/unread.json"

  mkdir -p "$repo/ts/node_modules/.bin"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/ts/node_modules/.bin/tsc"
  chmod +x "$repo/ts/node_modules/.bin/tsc"
  printf 'export const rules = {};\n' | tee "$repo/shared/rules.js" "$repo/shared/unread.js" >/dev/null
  printf 'import { rules } from "./shared/rules.js";\nexport default [{ rules }];\n' >"$repo/eslint.config.js"
  reruns "$repo/ts" svelte "$repo/shared/rules.js"
  reruns "$repo/ts" typescript "$repo/shared/rules.js" -- "$repo/shared/unread.js"

  printf 'line-length = 100\n' | tee "$repo/shared/ruff.toml" "$repo/shared/deep.toml" "$repo/shared/unread.toml" >/dev/null
  printf '[project]\nname = "py"\ndescription = "extend"\n' >"$repo/py/pyproject.toml"
  skips "$repo/py" python "$repo/shared/ruff.toml"
  printf '[tool.ruff]\nextend = "../shared/ruff.toml"\n' >"$repo/py/pyproject.toml"
  printf 'extend = "deep.toml"\n' >"$repo/shared/ruff.toml"
  reruns "$repo/py" python "$repo"/shared/{ruff,deep}.toml -- "$repo/shared/unread.toml"
  printf '[tool.ruff]\nextend = "../shared/late.toml"\n' >"$repo/py/pyproject.toml"
  reruns "$repo/py" python "$repo/shared/late.toml"
  mkdir -p "$repo/py/tests/bad"
  printf '[tool.ruff]\nextend = "./base.toml"\nbroken = = \n' >"$repo/py/tests/bad/pyproject.toml"
  skips "$repo/py" python "$repo/shared/unread.toml"
  printf '[tool.ruff]\nextend = "../../../shared/base.toml"\nbroken = = \n' >"$repo/py/tests/bad/pyproject.toml"
  never_repeats "$repo/py" python "a config that may extend one outside the app, and cannot be read,"
  rm "$repo/py/tests/bad/pyproject.toml"
  printf 'line-length = 100\n' >"$repo/shared/over.toml"
  printf "extend = '~/over.toml'\n" >"$repo/py/tools/ruff.toml"
  HOME="$repo/shared" reruns "$repo/py" python "$repo/shared/over.toml"
}
