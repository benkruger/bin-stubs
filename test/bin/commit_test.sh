#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
run_tests test_commit test_commit_message test_commit_review test_commit_unchanged test_commit_fix test_commit_cuts test_commit_rounds test_commit_stops test_commit_gate test_commit_failures test_commit_shipped_rules
