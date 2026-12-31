#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_root() {
  local app
  root_app
  root_steps src svelte '<p>{1+1}</p>' $'<script>\n  const unused = 1;\n</script>\n\n<p>Hi</p>' '<img src="a.png" />'
  plant web/tests/fail.test.js 'throw new Error("a nested app test ran in the root app");'
  plant .worktrees/feat/tests/fail.test.js 'throw new Error("a worktree test ran in the root app");'
  printf '.worktrees/\n' >>"$app/.gitignore"
  holds 1
}

section_root_types() {
  local app
  root_app
  add_app "$app/web" svelte
  plant node_modules/@types/plant/index.d.ts 'declare const plantGlobal: number;'
  with_typescript
  edit_json tsconfig.json '.compilerOptions.types += ["plant"]'
  typed_component src/Uses.svelte 'const n: number = plantGlobal;' '<p>{n}</p>'
  typed_component web/Wrong.svelte 'const n: number = "text";' '<p>{n}</p>'
  expect_ok leaf build
  typed_component src/Uses.svelte 'const n: number = missingGlobal;' '<p>{n}</p>'
  expect_fail leaf build
  build_named src/Uses.svelte missingGlobal || die "a root svelte app's build passed a name no type package declares"
}

run_sections root root_types
