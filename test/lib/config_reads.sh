#!/usr/bin/env bash

test_config_chains() {
  say "an app's hash covers the shared configs its own configs extend or import, and no other"
  local repo file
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
  for file in base.jsonc biome.json; do
    reruns "$repo/web" javascript "$repo/shared/$file"
  done
  skips "$repo/web" javascript "$repo/shared/unread.json"
  printf '{}\n' >"$repo/web/biome.json"
  printf '{ "extends": ["./shared/biome.json"] }\n' >"$repo/biome.json"
  reruns "$repo/web" javascript "$repo/shared/biome.json"

  mkdir -p "$repo/ts/node_modules/.bin"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/ts/node_modules/.bin/tsc"
  chmod +x "$repo/ts/node_modules/.bin/tsc"
  printf 'export const rules = {};\n' | tee "$repo/shared/rules.js" "$repo/shared/unread.js" >/dev/null
  printf 'import { rules } from "./shared/rules.js";\nexport default [{ rules }];\n' >"$repo/eslint.config.js"
  reruns "$repo/ts" typescript "$repo/shared/rules.js"
  reruns "$repo/ts" svelte "$repo/shared/rules.js"
  skips "$repo/ts" typescript "$repo/shared/unread.js"

  printf 'line-length = 100\n' | tee "$repo/shared/ruff.toml" "$repo/shared/deep.toml" "$repo/shared/unread.toml" >/dev/null
  printf '[project]\nname = "py"\ndescription = "extend"\n' >"$repo/py/pyproject.toml"
  skips "$repo/py" python "$repo/shared/ruff.toml"
  printf '[tool.ruff]\nextend = "../shared/ruff.toml"\n' >"$repo/py/pyproject.toml"
  printf 'extend = "deep.toml"\n' >"$repo/shared/ruff.toml"
  for file in ruff.toml deep.toml; do
    reruns "$repo/py" python "$repo/shared/$file"
  done
  skips "$repo/py" python "$repo/shared/unread.toml"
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

test_rubocop_chain() {
  say "a Rails app's hash covers the configs and cops RuboCop's own loader reads from outside it"
  local repo file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  seed_rails "$repo/rb"
  expect_ok leaf "$repo/rb" rails dependencies
  mkdir -p "$repo/shared/more"
  printf 'Style/Documentation:\n  Enabled: false\n' | tee "$repo/shared/base.yml" "$repo/shared/more/one.yml" \
    "$repo/shared/deep.yml" "$repo/shared/unread.yml" "$repo/rb/.rubocop_todo.yml" >/dev/null
  cp "$repo/rb/.rubocop.yml" "$WORK/rubocop.yml"
  printf 'inherit_from: .rubocop_todo.yml\n' >>"$repo/rb/.rubocop.yml"
  skips "$repo/rb" rails "$repo/shared/base.yml"
  {
    printf '%s\n' 'inherit_from:' '  - ../shared/base.yml' '  - ../shared/more/*.yml' 'require: ../shared/cop.rb'
    cat "$WORK/rubocop.yml"
  } >"$repo/rb/.rubocop.yml"
  printf 'inherit_from: deep.yml\n' >"$repo/shared/base.yml"
  printf '# frozen_string_literal: true\n' >"$repo/shared/cop.rb"
  for file in base.yml deep.yml more/one.yml cop.rb; do
    reruns "$repo/rb" rails "$repo/shared/$file"
  done
  skips "$repo/rb" rails "$repo/shared/unread.yml"
  mkdir -p "$repo/rb/test/bad" "$repo/rb/test/lost"
  printf 'inherit_from: gone.yml\n' >"$repo/rb/test/lost/.rubocop.yml"
  printf 'inherit_from: [\n' >"$repo/rb/test/bad/.rubocop.yml"
  skips "$repo/rb" rails "$repo/shared/unread.yml"
  reruns "$repo/rb" rails "$repo/shared/deep.yml"
  printf 'inherit_from: ../../../shared/gone.yml\n' >"$repo/rb/test/lost/.rubocop.yml"
  never_repeats "$repo/rb" rails "a fixture config that inherits a lost one outside the app"
  rm "$repo/rb/test/lost/.rubocop.yml"
  printf 'inherit_from: http://127.0.0.1:1/base.yml\n' >"$repo/rb/.rubocop.yml"
  never_repeats "$repo/rb" rails "a RuboCop config that cannot load"
}
