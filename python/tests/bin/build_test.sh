#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

section_build_plants() {
  local app stubs="$WORK/uv-stub"
  committed_app
  saying "$stubs/uv" "case \" \$* \" in" '  *" -m mypy "*)' '    mkdir -p .mypy_cache' '    : >.mypy_cache/half-written' \
    "    git ls-files --others --exclude-standard >>\"$WORK/seen\"" '    rm .mypy_cache/half-written' '    ;;' 'esac' \
    "exec \"$(command -v uv)\" \"\$@\""
  rm -rf "$app/.mypy_cache"
  PATH="$stubs:$PATH" expect_ok leaf build
  assert_eq "$(cat "$WORK/seen")" "" "the files git shows while the first mypy run writes its cache"
  printf 'def untyped(a):\n    return a\n' >"$app/src/untyped.py"
  expect_fail leaf build
  said "untyped.py:1: error: Function is missing a type annotation" "build let an untyped function through"
  rm "$app/src/untyped.py"
  printf 'value = 0\n\n\ndef late() -> int:\n    value = 1\n    global value\n    return value\n' >"$app/src/late.py"
  expect_fail leaf build
  said "name 'value' is assigned to before global declaration" "build let a file Python cannot compile through"
  put_back
  mv "$app/src" "$app/lib"
  mkdir -p "$app/build/x"
  printf 'def (\n' >"$app/build/x/broken.py"
  expect_ok leaf build
  rm -r "$app/build" "${app:?}/lib"
  put_back
  perl -0pi -e 's/(dev = \[)/$1"six", /' "$app/pyproject.toml"
  expect_fail leaf build
  said "does not match pyproject.toml" "build ran on a lockfile its manifest has moved past"
}

section_packages() {
  local app
  committed_app
  outside_tool mypy build
  mkdir "$app/scripts"
  printf '%s\n' '#!/usr/bin/env python3' 'from add import add' '' 'print(add(1, 2))' >"$app/scripts/deploy"
  expect_ok leaf build
  mkdir -p "$app/src/shop/migrations" "$app/tests/shop/migrations"
  printf '%s\n' 'class migrations:' '    class Migration:' '        atomic = True' '' '' 'class Migration(migrations.Migration):' \
    '    initial = True' >"$app/src/shop/migrations/0001_initial.py"
  printf '%s\n' 'import importlib' '' '' 'def test_initial() -> None:' \
    '    assert importlib.import_module("shop.migrations.0001_initial").Migration.initial' \
    >"$app/tests/shop/migrations/test_0001_initial.py"
  expect_ok leaf "test"
}

section_shebangs() {
  local app step
  committed_app
  mkdir -p "$app/scripts" "$app/tools"
  printf '%s\n' '#!/usr/bin/env python3' 'def go() -> int:' '    return 1' >"$app/scripts/migrate"
  printf '%s\n' '#!/usr/bin/env python3' 'def go() -> int:' '    return 2' >"$app/tools/seed"
  expect_ok leaf build
  rm -r "$app/tools"
  printf '%s\n' '#!/usr/bin/env python3' 'import os' 'def run(a):' '    return a' >"$app/scripts/deploy"
  for step in format lint build; do
    expect_fail leaf "$step"
    said "scripts/deploy" "$step skipped a script known by its shebang"
  done
  said "scripts/deploy:3: error: Function is missing a type annotation" "build did not check the types of a script known by its shebang"
  printf '%s\n' '#!/usr/bin/env python3' 'def run(' >"$app/scripts/deploy"
  expect_fail leaf build
  said "scripts/deploy" "build compiled no script known by its shebang"
}

run_sections build_plants packages shebangs
