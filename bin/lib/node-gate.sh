#!/usr/bin/env bash

# shellcheck source=../lib/gate.sh
. "${BASH_SOURCE[0]%/*}/gate.sh"

AUDIT_TOOL="npm audit"
AUDIT_FINDS="a moderate or worse advisory"
CHANGED_TESTS=sources
EVERY_RUN=(--settings)
STEP_WARNINGS="$NODE_WARNINGS"
TEST_FLAGS=(--all)

tally() {
  awk '$1 == "bin/test:" && $2 ~ /^[0-9]+$/ && $3 == "passed" && NF == 3 { n = $2 } END { if (n != "") print n " passed" }' "$1"
}
