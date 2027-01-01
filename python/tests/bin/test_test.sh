#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_testbar() {
  local app
  committed_app
  changed_scope $'def test_idle() -> None:\n    assert str(1) == "1"' \
    $'from add import add\n\n\ndef test_add() -> None:\n    assert add(1, 2) == 3\n\n\ndef test_adds_again() -> None:\n    assert add(2, 2) == 4' \
    src/half.py $'def half(n: int) -> float:\n    if n > 0:\n        return n / 2\n    return 0.0' \
    tests/test_half.py $'from half import half\n\n\ndef test_half() -> None:\n    assert half(4) == 2'
}

section_gap() {
  local app
  committed_app
  PYTEST_ADDOPTS=--no-cov expect_ok leaf "test"
  said "$HELD_ONE" "test let PYTEST_ADDOPTS reach pytest"
  coverage_gap $'def add(a: int, b: int) -> int:\n    if a > 0:\n        return a + b\n    return b' \
    'bin/test: src/add\.py at 3/4 stmts 1/2 branches \(need 100/100\)'
}

section_test_plants() {
  local app
  committed_app
  printf 'import nosuch\n' >"$app/tests/conftest.py"
  expect_fail leaf "test"
  said "pytest wrote no coverage report" "test passed a run that measured nothing"
  put_back
  perl -0pi -e 's/(\[tool\.pytest\.ini_options\]\n)/$1addopts = "--no-cov"\n/' "$app/pyproject.toml"
  grep -q 'addopts = "--no-cov"' "$app/pyproject.toml" || die "python addopts plant did not land"
  expect_ok leaf "test"
  said "$HELD_ONE" "test let the app's pytest options drop coverage"
  put_back
  printf '%s\n' '' '' 'def test_warns() -> None:' '    import warnings' '' \
    '    warnings.warn("old", DeprecationWarning, stacklevel=1)' >>"$app/$TWIN"
  expect_fail leaf "test"
  said "DeprecationWarning: old" "test let a warning through"
  put_back
  outside_tool pytest "test"
  outside_src
  expect_ok leaf "test"
  said "$HELD_ONE" "test missed a source outside src/"
}

section_unmeasured() {
  local app
  committed_app
  printf 'def helper() -> int:\n    return 1\n' >"$app/src/test_helpers.py"
  expect_fail leaf "test"
  said "no mirrored test for src/test_helpers.py" "test let a source named like a test go untested"
  put_back
  mkdir -p "$app/src/loose" "$app/tests/loose"
  printf 'def helper() -> int:\n    return 1\n' >"$app/src/loose/helper.py"
  printf 'def test_helper() -> None:\n    assert str(1) == "1"\n' >"$app/tests/loose/test_helper.py"
  expect_fail leaf "test"
  said "bin/test: src/loose/helper.py has no coverage row (need 100%)" "test passed a source its coverage report never listed"
  put_back
  outside_src
  mkdir -p "$app/pkg" "$app/lib/pkg" "$app/tests/lib/pkg"
  printf '%s\n' 'def orphan() -> int:' '    return 1' >"$app/pkg/orphan.py"
  cp "$app/pkg/orphan.py" "$app/lib/pkg/orphan.py"
  printf '%s\n' 'from lib.pkg.orphan import orphan' '' '' 'def test_orphan() -> None:' '    assert orphan() == 1' \
    >"$app/tests/lib/pkg/test_orphan.py"
  expect_fail leaf "test"
  said "bin/test: pkg/orphan.py has no coverage row (need 100%)" "test matched a source to another file's coverage row"
}

section_pairs() {
  local app
  committed_app
  rm "$app/$SOURCE"
  : >"$app/add.py"
  expect_fail leaf "test" "$TWIN"
  said "bin/test: no source for test $TWIN" "test took a non-source file for a test's source"
  put_back
  printf '%s\n' 'def other() -> int:' '    return 2' >"$app/src/other.py"
  printf '%s\n' 'from other import other' '' '' 'def test_other() -> None:' '    assert other() == 2' \
    >"$app/tests/other_test.py"
  expect_ok leaf "test"
  save_all "a source with a _test.py twin"
  rm "$app/src/other.py"
  expect_fail leaf ci --changed --test
  said "bin/test: no source for test tests/other_test.py" "ci --changed passed a deleted source whose _test.py twin stays"
}

section_strays() {
  local app
  committed_app
  stray_paths
  empty_twin 'import add'
  rm -r "$app/tests"
  expect_fail leaf "test"
  said "ERROR: file or directory not found: tests" "test passed an app with no tests"
}

run_sections testbar gap test_plants unmeasured pairs strays
