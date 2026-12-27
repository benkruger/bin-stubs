#!/usr/bin/env bash

# shellcheck source=../../lib/node-inputs.sh
. "${BASH_SOURCE[0]%/*}/../../lib/node-inputs.sh"

ancestor_names() {
  echo .nvmrc package.json biome.json biome.jsonc .biome.json .biome.jsonc .editorconfig .c8rc .c8rc.json .nycrc \
    .nycrc.json .mocharc.cjs .mocharc.js .mocharc.mjs .mocharc.yaml .mocharc.yml .mocharc.jsonc .mocharc.json
}

config_chains() {
  local configs=() name
  while IFS= read -r name; do
    configs+=("$name")
  done < <(
    git ls-files --cached --others --exclude-standard -- ':(glob)**/biome.json' ':(glob)**/biome.jsonc' \
      ':(glob)**/.biome.json' ':(glob)**/.biome.jsonc' "${LEFT_OUT[@]+"${LEFT_OUT[@]/#/:(exclude,literal)}"}"
    configs_above biome.json biome.jsonc .biome.json .biome.jsonc
  )
  [ "${#configs[@]}" -eq 0 ] || extends_chain "${configs[@]}"
}

outside_seeds() {
  import_seeds
}
