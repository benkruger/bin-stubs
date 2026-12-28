#!/usr/bin/env bash

# shellcheck source=../lib/gate.sh
. "${BASH_SOURCE[0]%/*}/gate.sh"

AUDIT_TOOL="npm audit"
AUDIT_FINDS="a moderate or worse advisory"
CHANGED_TESTS=sources
EVERY_RUN=(--settings)
STEP_WARNINGS="$NODE_WARNINGS"
TEST_FLAGS=(--all)
