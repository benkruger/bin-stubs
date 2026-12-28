#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load qa

test_qa_routing() {
  say "bin/qa runs the qa script of the one app it names"
  qa_repo
  run_log "${repo:?}/bin/qa"
  assert_rc 2 "bin/qa with no app"
}

run_tests test_qa_routing
