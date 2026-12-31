#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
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
  mv "$WORK/biome.keep" "$app/biome.json"
}

language_sections javascript biome
