#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language seeds

section_biome() {
  local lang="$1" app
  fresh_app
  old_biome "$app/biome.json"
  expect_ok leaf "$app" "$lang" dependencies
  biome_migrations "$app"
  expect_ok leaf "$app" "$lang" test
}

old_biome() {
  cat >"$1" <<'EOF'
{
  "$schema": "https://biomejs.dev/schemas/2.0.0/schema.json",
  "formatter": {
    "indentStyle": "space"
  }
}
EOF
}

biome_migrations() {
  local app="$1" name
  grep -q "schemas/2.0.0" "$app/biome.json" && die "javascript bin/dependencies left biome.json on an older Biome"
  mv "$app/biome.json" "$WORK/biome.keep"
  expect_ok leaf "$app" javascript dependencies
  for name in .biome.json .biome.jsonc; do
    old_biome "$app/$name"
    expect_ok leaf "$app" javascript dependencies
    grep -q "schemas/2.0.0" "$app/$name" && die "javascript bin/dependencies left $name on an older Biome"
    rm "$app/$name"
  done
  biome_above "$app"
  mv "$WORK/biome.keep" "$app/biome.json"
}

biome_above() {
  local app="$1" top at name="${1##*/}"
  top="${app%/*}"
  mkdir "$WORK/outside"
  mv "$top" "$WORK/outside/repo"
  ln -s "$WORK/outside/repo" "$top"
  old_biome "$WORK/outside/biome.json"
  old_biome "$WORK/outside.keep"
  for at in "$WORK/outside/repo" "$top"; do
    expect_ok leaf "$at/$name" javascript dependencies
    cmp -s "$WORK/outside/biome.json" "$WORK/outside.keep" ||
      die "javascript bin/dependencies rewrote a Biome config outside the repo, run in $at"
  done
  jq '. + {linter: {rules: {suspicious: {noConsole: "error"}}}}' "$WORK/outside.keep" >"$top/biome.json"
  expect_ok leaf "$app" javascript dependencies
  grep -q "schemas/2.0.0" "$top/biome.json" && die "javascript bin/dependencies left the repo's shared Biome config on an older Biome"
  assert_eq "$(jq .root "$top/biome.json")" null "the root key bin/dependencies leaves in the repo's shared Biome config"
  expect_ok leaf "$app" javascript dependencies
  printf 'console.log("x");\n' >"$app/src/log.js"
  expect_fail leaf "$app" javascript lint src/log.js
  grep -q "noConsole" "${LAST_LOG}" || die "javascript bin/lint lost the rules of the repo's shared Biome config"
  rm "$app/src/log.js" "$top/biome.json" "$top"
  mv "$WORK/outside/repo" "$top"
  rm -r "$WORK/outside" "$WORK/outside.keep"
}

language_sections javascript biome
