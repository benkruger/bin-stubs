#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_twins() {
  say "an app's test pairs each source with its test, and holds each source to its coverage"
  twins_case "$lang/bin/lib/twins.sh"
}

run_tests test_twins
