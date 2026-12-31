#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_twins() {
  say "Python's test pairs each source with its test, and holds each source to its coverage"
  twins_case python/bin/lib/twins.sh
}

run_tests test_twins
