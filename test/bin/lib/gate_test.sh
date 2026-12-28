#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load gate

test_gate() {
  say "a language's ci runs its four steps, skips them until one of its own files changes, and fails without its packages"
  local repo step ran
  repo="$(gate_repo)"
  keep "$repo"
  ran="$WORK/ran"
  printf 'kept\n' >"$repo/app/kept.txt"
  printf '%s\n' '#!/usr/bin/env bash' 'toolchain_check() { return 0; }' "packages_check() { [ -f \"$WORK/packages\" ]; }" \
    >"$repo/bin/_x/lib/toolchain.sh"
  for step in format lint build test; do
    gate_script "$repo/bin/_x/$step" <<<"echo \"$step \$*\" >>\"$ran\""
  done
  gate_script "$repo/bin/_x/ci" <<'EOF'
. "$here/../lib/gate.sh"
TEST_FLAGS=(--all)
lang_changed_files() { changed_files --; }
is_source() { [ "$1" = untested.x ]; }
is_test() { return 1; }
is_stray_test() { return 1; }
test_for_source() { echo "$1.test"; }
tally() { echo "3 passed"; }
run_ci "$@"
EOF
  run_log env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  assert_rc 1 "a ci with no packages"
  grep -qx "bin/ci: gate RED (main) — packages are not installed (above)." "${LAST_LOG}" || die "a ci with no packages did not say so"
  [ ! -e "$ran" ] || die "a ci with no packages ran a step"
  : >"$WORK/packages"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  grep -qx "bin/ci: gate green (main) — 3 passed — sentinel written." "${LAST_LOG}" || die "a green ci did not say so"
  assert_eq "$(sort "$ran")" "$(printf '%s\n' 'build ' 'format --check --all' 'lint --all' 'test --all')" "the steps a ci ran"
  : >"$ran"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  [ ! -s "$ran" ] || die "a ci ran again with nothing changed"
  printf 'new\n' >"$repo/bin/_x/lib/new.sh"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  [ -s "$ran" ] || die "a ci skipped after a file of its language changed"
  printf 'one\n' >"$repo/app/untested.x"
  printf 'more\n' >>"$repo/app/kept.txt"
  : >"$ran"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci" --changed
  assert_eq "$(sort "$ran")" \
    "$(printf '%s\n' 'build ' 'format --check kept.txt untested.x' 'lint kept.txt untested.x' 'test untested.x')" \
    "the steps a changed run ran, on a source with no test"
}

run_tests test_gate
