#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

section_root_settings() {
  local app name
  committed_app
  for name in .prettierrc.js app.config.js karma.conf.js vitest.setup.ts vitest-setup.js vitest.workspace.js next-env.d.ts \
    gulpfile.js .storybook/main.js knexfile.js webpack.common.js codegen.ts plopfile.js jest-setup.js jest.polyfills.js \
    src/setupTests.js config/webpack.config.js config/jest.config.cjs config/paths.config.mjs config/vite.config.ts \
    playwright/global-setup.ts; do
    plant "$name" 'export {};'
  done
  holds 1
  put_back
  for name in "config/server.$EXT" "src/config/app.config.$EXT" "src/lib/setupTests.$EXT" "src/app.config.$EXT"; do
    doubling "$name"
    expect_fail leaf "test" "$name"
    said "bin/test: no mirrored test for $name " "test took the source $name for a settings file"
    rm "$app/$name"
  done
}

section_setup_files() {
  local app
  committed_app
  plant "boot.$EXT" 'export {};'
  untwinned "boot.$EXT" "tests/boot.test.$EXT"
  set_up_by "boot.$EXT"
  holds 1
}

run_sections root_settings setup_files
