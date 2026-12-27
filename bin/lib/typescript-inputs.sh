#!/usr/bin/env bash

# shellcheck source=node-inputs.sh
. "${BASH_SOURCE[0]%/*}/node-inputs.sh"

typescript_names() {
  echo .gitattributes eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts \
    eslint.config.cts .nvmrc package.json .editorconfig .prettierrc .prettierrc.json .prettierrc.yaml \
    .prettierrc.yml .prettierrc.json5 .prettierrc.js .prettierrc.mjs .prettierrc.cjs .prettierrc.ts .prettierrc.mts \
    .prettierrc.cts .prettierrc.toml prettier.config.js prettier.config.mjs prettier.config.cjs prettier.config.ts \
    prettier.config.mts prettier.config.cts
}

ancestor_names() {
  typescript_names
}

config_chains() {
  [ ! -f tsconfig.json ] || extends_chain tsconfig.json
}

typescript_seeds() {
  local listed
  if listed="$("$(node_bin tsc)" --listFilesOnly -p tsconfig.json 2>/dev/null)"; then
    printf '%s\n' "$listed" | sed 's/^/path\t/'
  else
    printf 'unresolved\ttsc\n'
  fi
}

outside_seeds() {
  [ ! -f tsconfig.json ] || typescript_seeds
  import_seeds
}
