#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language twins

test_sources_typescript() {
  say "TypeScript pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_typescript/lib/sources.sh" "src/a/b.ts tests/a/b.test.ts" "src/c.tsx tests/c.test.tsx" \
    "src/d.js tests/d.test.js" "server.js tests/server.test.ts"
}

language_sections typescript source_rules
run_tests test_sources_typescript
