#!/usr/bin/env bash

# shellcheck source=../../lib/typescript-inputs.sh
. "${BASH_SOURCE[0]%/*}/../../lib/typescript-inputs.sh"

ancestor_names() {
  echo "$(typescript_names)" svelte.config.js svelte.config.mjs svelte.config.cjs svelte.config.ts svelte.config.mts
}
