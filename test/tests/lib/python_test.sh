#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load guards

test_python_finder() {
  say "the Python scan uses python3 when uv is not installed, and says so when uv finds no Python"
  local dir="$WORK/finder" python
  python="$(command -v python3)"
  mkdir -p "$dir/plain" "$dir/uv" "$dir/app"
  ln -s "$python" "$dir/plain/python3"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$dir/uv/uv"
  chmod +x "$dir/uv/uv"
  printf 'def broken(:\n' >"$dir/app/a.py"
  LAST_LOG="$WORK/finder.log"
  (
    cd "$dir/app" || exit
    # shellcheck source=../../tests/lib/python.sh
    . "$BIN_STUBS/tests/lib/python.sh"
    PATH="$dir/plain" python_marks . a.py
  ) >"${LAST_LOG}" 2>&1
  grep -q "^error a.py:1: Python .* cannot parse it" "${LAST_LOG}" || die "the scan did not run on python3: $(cat "${LAST_LOG}")"
  (
    cd "$dir/app" || exit
    # shellcheck source=../../tests/lib/python.sh
    . "$BIN_STUBS/tests/lib/python.sh"
    PATH="$dir/uv:$PATH" python_marks . a.py
  ) >"${LAST_LOG}" 2>&1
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
  mkdir -p "$repo/bin"
  cat >"$repo/bin/check.py" <<'EOF'
import subprocess

LIMIT = 5
COMMANDS = [
    ["uv", "run", "pytest", "--timeout", str(LIMIT)],
    ["pytest"] + ["-q", f"--timeout={LIMIT}"],
    [ROOT + "/.venv/bin/pytest", "--timeout=5"],
    ["deploy", "--timeout=5"],
]
subprocess.run("cd app; pytest --timeout=5", shell=True)
print("don't raise --timeout")
EOF
  run_log "$repo/tests/guards"
  assert_found tests/conftest.py "$SKIP_FOUND" "8 12 16"
  assert_found tests/test_limits.py "$SKIP_FOUND" 17
  assert_found tests/test_limits.py "raises the test time limit" 10
  assert_found bin/check.py "raises the test time limit" "5 6 7 10"
}

run_tests test_python_results test_python_finder
