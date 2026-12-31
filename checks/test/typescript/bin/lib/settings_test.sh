#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load language node_sources seeds

section_root_settings() {
  local lang="$1" app name settings
  committed_app
  settings=(.prettierrc.js app.config.js karma.conf.js vitest.setup.ts vitest-setup.js vitest.workspace.js next-env.d.ts
    gulpfile.js .storybook/main.js knexfile.js webpack.common.js codegen.ts plopfile.js jest-setup.js jest.polyfills.js
    src/setupTests.js config/webpack.config.js config/jest.config.cjs config/paths.config.mjs config/vite.config.ts)
  mkdir -p "$app/.storybook" "$app/config"
  for name in "${settings[@]}"; do
    printf 'export {};\n' >"$app/$name"
  done
  holds_sources "$app" "$lang" 1
  for name in "${settings[@]}"; do
    rm "$app/$name"
  done
  for name in config/server.ts src/config/app.config.ts src/lib/setupTests.ts src/app.config.ts; do
    mkdir -p "$app/${name%/*}"
    doubling "$app/$name"
    expect_fail leaf "$app" "$lang" test "$name"
    grep -q "^bin/test: no mirrored test for $name " "${LAST_LOG}" || die "$lang test took the source $name for a settings file"
    rm "$app/$name"
  done
}

language_sections typescript root_settings
