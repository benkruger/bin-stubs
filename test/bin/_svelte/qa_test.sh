#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load qa

test_qa_svelte() {
  say "svelte bin/qa"
  qa_repo
  qa_playwright svelte
}

run_tests test_qa_svelte
