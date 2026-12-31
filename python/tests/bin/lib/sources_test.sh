#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

test_sources_python() {
  say "Python pairs each source with its twin test"
  sources_case python/bin/lib/sources.sh "src/a/b.py tests/a/test_b.py" "src/c.py tests/test_c.py"
}

section_source_rules() {
  local app stray="bin/test: integration/test_api.py is a pytest file outside tests/, which bin/test never runs"
  committed_app
  mkdir -p "$app/src/pkg" "$app/tests/pkg" "$app/scripts"
  : >"$app/src/pkg/__init__.py"
  printf '%s\n' 'def mul(a: int, b: int) -> int:' '    return a * b' >"$app/src/pkg/mul.py"
  printf '%s\n' 'from pkg.mul import mul' '' '' 'def test_mul() -> None:' '    assert mul(2, 3) == 6' \
    >"$app/tests/pkg/test_mul.py"
  printf 'print("seed")\n' >"$app/scripts/seed.py"
  expect_ok leaf ci --changed
  expect_ok leaf ci --force
  printf '%s\n' 'def unused() -> int:' '    return 1' >"$app/src/pkg/__init__.py"
  expect_fail leaf ci --changed
  said "bin/test: src/pkg/__init__.py at" "ci --changed passed an edited __init__.py below the bar"
  printf '%s\n' 'def version() -> str:' '    return "1"' >"$app/src/pkg/__init__.py"
  printf '%s\n' 'from pkg import version' '' '' 'def test_version() -> None:' '    assert version() == "1"' \
    >"$app/tests/pkg/test___init__.py"
  expect_ok leaf "test" tests/pkg/test_mul.py src/pkg/__init__.py
  said "bin/test: coverage bar held on 2 source(s)" "bin/test on an __init__.py ran only the other named tests"
  put_back
  mkdir -p "$app/integration"
  printf '%s\n' 'def test_api() -> None:' '    assert str(1) == "1"' >"$app/integration/test_api.py"
  expect_fail leaf "test"
  said "$stray" "test passed a test file that never runs"
  expect_fail leaf ci --changed
  said "$stray" "ci --changed passed a test file that never runs"
  put_back
  mkdir -p "$app/tests/test_support"
  : >"$app/tests/test_support/__init__.py"
  printf '%s\n' 'def make() -> int:' '    return 1' >"$app/tests/test_support/factories.py"
  expect_ok leaf "test"
}

run_sections source_rules
run_tests test_sources_python
