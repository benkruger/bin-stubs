#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load qa

test_qa_typescript() {
  say "typescript bin/qa"
  qa_repo
  qa_playwright typescript
}

run_tests test_qa_typescript
