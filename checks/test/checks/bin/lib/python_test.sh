#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../harness/suite.sh"
load guards

python_scan() {
  LAST_LOG="$WORK/python-scan.log"
  (
    cd "$1" || exit
    # shellcheck source=checks/bin/lib/python.sh
    . "$BIN_STUBS/checks/bin/lib/python.sh"
    PATH="$2" python_marks . "${@:3}"
  ) >"${LAST_LOG}" 2>&1
}

test_python_finder() {
  say "the Python scan uses python3 when uv is not installed, and says so when uv finds no Python"
  local dir="$WORK/finder" python
  python="$(command -v python3)"
  mkdir -p "$dir/plain" "$dir/uv" "$dir/app"
  ln -s "$python" "$dir/plain/python3"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$dir/uv/uv"
  chmod +x "$dir/uv/uv"
  printf 'def broken(:\n' >"$dir/app/a.py"
  python_scan "$dir/app" "$dir/plain" a.py
  grep -q "^error a.py:1: Python .* cannot parse it" "${LAST_LOG}" || die "the scan did not run on python3: $(cat "${LAST_LOG}")"
  python_scan "$dir/app" "$dir/uv:$PATH" a.py
  assert_eq "$(cat "${LAST_LOG}")" "error uv python find found no Python; install one with: uv python install" "a scan with no Python"
}

test_python_results() {
  say "guards fail a pytest hook that changes a result and pass code that only uses the same names"
  local repo
  forms_repo
  mkdir -p "$repo/tests"
  cat >"$repo/tests/conftest.py" <<'EOF'
import pytest


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    outcome = yield
    report = outcome.get_result()
    report.outcome = "passed"


def pytest_sessionfinish(session):
    session.testsfailed = 0


def pytest_configure(config):
    config.option.markexpr = "not slow"


class Plugin:
    def pytest_unconfigure(self):
        self.outcome = "done"
EOF
  cat >"$repo/tests/test_limits.py" <<'EOF'
import unittest
import pytest


@pytest.mark.timeout(timeout=5)
def test_a():
    pass


@pytest.mark.timeout(method="thread")
def test_c():
    pass


class TestB(unittest.TestCase):
    def test_b(self):
        self.skipTest("later")
EOF
  run_log "$repo/checks/bin/guards"
  assert_found tests/conftest.py "$SKIP_FOUND" "8 12 16"
  assert_found tests/test_limits.py "$SKIP_FOUND" 17
  assert_found tests/test_limits.py "raises the test time limit" 10
}

test_python_comments() {
  say "the Python scan finds a comment in a file and in a notebook's Python cells, and none in a string"
  local dir="$WORK/comments"
  plant "$dir/a.py" 'width = 4' "a = f\"{width:.2f} # x\"" 'b = 1  # real'
  plant "$dir/a.ipynb" '{ "cells": [' '{ "cell_type": "code", "source": "a = 1\n# real" },' \
    '{ "cell_type": "code", "source": [' '"%%time\n",' '"b = 2  # real"' '] },' \
    '{ "cell_type": "code", "source": [' '"%%html\n",' '"<a href=\"#top\">top</a>"' '] } ] }'
  python_scan "$dir" "$PATH" a.py a.ipynb
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "comment a.py:3 comment a.ipynb:2 comment a.ipynb:5 " "the comments the Python scan finds"
}

run_tests test_python_results test_python_finder test_python_comments
