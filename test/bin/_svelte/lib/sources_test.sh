#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language language_cases twins

test_sources_svelte() {
  say "Svelte pairs each component and script with its test, in tests/ or beside it"
  sources_case "$BIN_STUBS/bin/_svelte/lib/sources.sh" "src/a/B.svelte tests/a/B.test.js" "src/C.svelte src/C.test.ts" \
    "src/d.svelte.js tests/d.svelte.test.js" "src/f.ts src/f.spec.ts" "lib/g.js tests/lib/g.test.js"
}

test_file_kinds_svelte() {
  say "Svelte tells a test from a source by its name"
  assert_eq "$(kinds_of "$WORK/kinds" "$BIN_STUBS/bin/_svelte/lib/sources.sh" src/a.spec.ts src/a.d.ts src/a.ts)" \
    $'src/a.spec.ts test\nsrc/a.d.ts neither\nsrc/a.ts source' "Svelte's kinds"
}

language_sections svelte source_rules
run_tests test_sources_svelte test_file_kinds_svelte
