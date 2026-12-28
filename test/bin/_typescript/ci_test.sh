#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load changed_ci ci_plants language node_gate plants same_checks seeds

section_changed_ci() {
  local repo app src bin step args_log saved step_lines
  committed_app
  src="$(source_of "$lang")"
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci --changed passed unformatted code"
  formatted "$app" "$lang" && die "$lang ci --changed rewrote unformatted code"
  step_lines="$(grep -E '^bin/ci: \[[1-4]/4\] ' "${LAST_LOG}" | awk '{print $2, $3}')"
  assert_eq "$step_lines" "$(printf '%s\n' '[1/4] format' '[2/4] lint' '[3/4] build' '[4/4] test')" \
    "$lang ci --changed step order"
  expect_ok leaf "$app" "$lang" format --all
  expect_ok leaf "$app" "$lang" ci
  saved="$(passes_of "$repo")"
  [ -n "$saved" ] || die "$lang plain ci wrote no sentinel"
  bin="$repo/bin/_$lang"
  args_log="$WORK/step-args-$lang"
  : >"$args_log"
  for step in format lint test; do
    mv "$bin/$step" "$bin/$step.real"
    cat >"$bin/$step" <<EOF
#!/usr/bin/env bash
printf '%s:%s\n' "$step" "\$*" >>"$args_log"
exec bash -c '. "\$0.real"' "\$0" "\$@"
EOF
    chmod +x "$bin/$step"
  done
  formatted_edit "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  for step in format lint test; do
    mv "$bin/$step.real" "$bin/$step"
  done
  case "$lang" in
    rust)
      grep -qxF "format:--check --all" "$args_log" || die "$lang ci --changed did not format the whole crate"
      grep -qxF "lint:--all" "$args_log" || die "$lang ci --changed did not lint the whole crate"
      grep -qxF "test:" "$args_log" || die "$lang ci --changed did not test the whole crate"
      ;;
    ios)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:" "$args_log" || die "$lang ci --changed did not test the whole suite"
      ;;
    shell)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:test/run test/add_test.sh" "$args_log" || die "$lang ci --changed did not test only the twin"
      ;;
    typescript | javascript | svelte)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:--settings $src" "$args_log" || die "$lang ci --changed did not test only $src"
      ;;
    python)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:tests/test_add.py" "$args_log" || die "$lang ci --changed did not test only the twin"
      ;;
    rails)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:test/models/add_test.rb" "$args_log" || die "$lang ci --changed did not test only the twin"
      ;;
  esac
  assert_eq "$(passes_of "$repo")" "$saved" "$lang ci --changed wrote a sentinel"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang plain ci skipped after ci --changed"
}

section_sentinels() {
  local repo app saved tests step mode
  fresh_app
  case "$lang" in
    ios | shell) ;;
    *)
      expect_fail leaf "$app" "$lang" ci
      grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ci ran without its packages"
      expect_fail leaf "$app" "$lang" test
      grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang test ran without its packages"
      expect_ok leaf "$app" "$lang" ci --changed --files
      ;;
  esac
  expect_ok leaf "$app" "$lang" dependencies
  case "$lang" in
    typescript | javascript | svelte)
      cp "$app/package-lock.json" "$WORK/lock.keep"
      jq '.packages |= with_entries(if .key | startswith("node_modules/") then .value.version = "99.0.0" else . end)' \
        "$WORK/lock.keep" >"$app/package-lock.json"
      expect_fail leaf "$app" "$lang" test
      grep -q "node_modules does not match package-lock.json; run bin/dependencies" "${LAST_LOG}" ||
        die "$lang ran on packages its lockfile does not pin"
      mv "$WORK/lock.keep" "$app/package-lock.json"
      ;;
  esac
  expect_fail leaf "$app" "$lang" ci
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed unformatted code"
  formatted "$app" "$lang" && die "$lang ci rewrote the source"
  expect_ok leaf "$app" "$lang" format --all
  formatted "$app" "$lang" || die "$lang format did not rewrite the source"
  expect_ok leaf "$app" "$lang" ci
  grep -q "bin/ci: \[1/4\] format" "${LAST_LOG}" || die "$lang did not print the format step"
  grep -q "bin/ci: \[4/4\] test" "${LAST_LOG}" || die "$lang did not print the test step"
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang first run did not write a sentinel"
  green_tally "$app" "$lang"
  saved="$(passes_of "$repo")"
  assert_eq "$(sed -E 's/-[0-9a-f]{64}$//' <<<"$saved" | sort -u | tr '\n' ' ')" "./build ./format ./lint ./test " \
    "the passes $lang saved, each named by its step and hash"
  npm_config_registry=http://127.0.0.1:1/ expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" && die "$lang second run rewrote the sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang skip changed the hash"
  echo "sibling" >"$repo/NOTES.txt"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" && die "$lang sibling edit rewrote the sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang sibling edit changed the hash"
  printf '\n' >>"$repo/bin/_$lang/build"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang kept its saved pass after its own script changed"
  tests="$(passes_of "$repo" | grep -F ./test-)"
  red_file "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci
  assert_eq "$(passes_of "$repo" | grep -F ./test-)" "$tests" "$lang saved a pass for the step that failed"
  expect_fail leaf "$app" "$lang" ci
  for step in "1/4] format" "2/4] lint" "3/4] build"; do
    grep -qF "[$step ✓ (unchanged since it passed)" "${LAST_LOG}" || die "$lang reran [$step on the tree it passed"
  done
  grep -qF "[4/4] test ✗" "${LAST_LOG}" || die "$lang did not rerun the step that failed"
  expect_fail leaf "$app" "$lang" ci --force
  grep -qF "(unchanged since it passed)" "${LAST_LOG}" && die "$lang --force skipped a step"
  rm -f "$app/tests/red.test.ts" "$app/tests/red.test.js" "$app/tests/test_red.py" \
    "$app/test/red_test.rb" "$app/tests/red.rs" "$app/Tests/AppTests/RedTests.swift" "$app/red" "$app/test/red_test.sh"
  if orphan_file "$app" "$lang"; then
    expect_fail leaf "$app" "$lang" ci
    grep -q "bin/test: no source for test" "${LAST_LOG}" || die "$lang passed a test with no source"
    case "$lang" in
      javascript | python)
        grep -q "bin/test: no source for test tests/orphan_test" "${LAST_LOG}" ||
          die "$lang passed a test its runner names *_test with no source"
        ;;
    esac
    rm -f "$app/tests/orphan.test.ts" "$app/tests/orphan.test.js" "$app/tests/test_orphan.py" \
      "$app/test/orphan_test.rb" "$app/tests/orphan_test.js" "$app/tests/orphan_test.py"
  fi
  mode="$(mode_file_of "$lang")"
  [ -f "$app/$mode" ] || printf 'notes\n' >"$app/$mode"
  cp "$repo/bin/_$lang/test" "$WORK/test.keep"
  awk -v m="$mode" '{ print } !done && /^\. .*\/lib\/start\.sh"$/ { print "chmod +x " m; done = 1 }' \
    "$WORK/test.keep" >"$repo/bin/_$lang/test"
  expect_ok leaf "$app" "$lang" ci --force
  grep -q "no sentinel: " "${LAST_LOG}" || die "$lang --force saved a pass for a file its own run changed"
  [ -x "$app/$mode" ] || die "$lang test step did not change $mode during the run"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang did not write once its files held still"
  cat "$WORK/test.keep" >"$repo/bin/_$lang/test"
  chmod -x "$app/$mode"
  [ -n "$(passes_of "$repo")" ] || die "$lang kept no saved pass"
}

section_changed() {
  local repo app
  committed_app
  deleted_change "$app" "$lang"
  unformat "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed --files
  assert_eq "$(cat "${LAST_LOG}")" "$(source_of "$lang")" "$lang ci --changed --files"
  expect_fail leaf "$app" "$lang" format --check "$(dirname "$(source_of "$lang")")"
  formatted "$app" "$lang" && die "$lang format --check rewrote a file in the folder it was given"
  expect_ok leaf "$app" "$lang" format
  formatted "$app" "$lang" || die "$lang format skipped an edited tracked file"
  unformat "$app" "$lang"
  expect_fail leaf_only format "$app" "$lang" ci --changed
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci --changed passed an unformatted file"
  formatted "$app" "$lang" && die "$lang ci --changed rewrote the edited file"
  expect_ok leaf "$app" "$lang" format --all
  : >"$WORK/listings"
  formatted_edit "$app" "$lang"
  PATH="$(listing_counter):$PATH" LISTING_LOG="$WORK/listings" expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(sort "$WORK/listings" | tr '\n' ' ')" "diff others " "the times $lang ci --changed listed the changed files"
  formatted_edit "$app" "$lang"
  unformat "$app" "$lang"
  git -C "$repo" commit -q -a -m "$lang unformatted"
  expect_fail leaf_only format "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed a committed unformatted file"
  formatted "$app" "$lang" && die "$lang ci rewrote a committed file"
  red_file "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci did not report its format step failing"
  grep -q "step 'test' failed" "${LAST_LOG}" || die "$lang ci stopped at its first failing step"
}

section_changed_files() {
  local repo app
  committed_app
  changed_readers "$app" "$lang"
  changed_checks "$app" "$lang"
  twinless "$app" "$lang"
}

red_file() {
  local app="$1" lang="$2"
  case "$lang" in
    svelte) idle_test red 0 >"$app/tests/red.test.js" ;;
    typescript)
      cat >"$app/tests/red.test.ts" <<'EOF'
import { expect, test } from "vitest";

test("red", () => {
  expect(1).toBe(0);
});
EOF
      ;;
    javascript)
      cat >"$app/tests/red.test.js" <<'EOF'
import assert from "node:assert/strict";
import test from "node:test";

test("red", () => {
  assert.equal(1, 0);
});
EOF
      ;;
    python)
      cat >"$app/tests/test_red.py" <<'EOF'
def test_red() -> None:
    assert str(1) == "0"
EOF
      ;;
    rails)
      cat >"$app/test/red_test.rb" <<'EOF'
# frozen_string_literal: true

require 'test_helper'

class RedTest < ActiveSupport::TestCase
  test 'fails' do
    assert_equal 1, 0
  end
end
EOF
      ;;
    rust)
      mkdir -p "$app/tests"
      cat >"$app/tests/red.rs" <<'EOF'
#[test]
fn red() {
    assert_eq!(1, 0);
}
EOF
      ;;
    ios)
      cat >"$app/Tests/AppTests/RedTests.swift" <<'EOF'
import Testing

@Test func red() {
  #expect(1 == 0)
}
EOF
      ;;
    shell)
      printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo red' >"$app/red"
      printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'exit 1' >"$app/test/red_test.sh"
      chmod +x "$app/red" "$app/test/red_test.sh"
      ;;
  esac
}

orphan_file() {
  local app="$1" lang="$2"
  case "$lang" in
    svelte) idle_test orphan 1 >"$app/tests/orphan.test.js" ;;
    typescript)
      printf '%s\n' 'import { expect, test } from "vitest";' '' 'test("orphan", () => {' \
        '  expect(1).toBe(1);' '});' >"$app/tests/orphan.test.ts"
      ;;
    javascript)
      printf '%s\n' 'import assert from "node:assert/strict";' 'import test from "node:test";' '' \
        'test("orphan", () => {' '  assert.equal(1, 1);' '});' >"$app/tests/orphan.test.js"
      cp "$app/tests/orphan.test.js" "$app/tests/orphan_test.js"
      ;;
    python)
      printf '%s\n' 'def test_orphan() -> None:' '    assert str(1) == "1"' >"$app/tests/test_orphan.py"
      cp "$app/tests/test_orphan.py" "$app/tests/orphan_test.py"
      ;;
    rails)
      printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' \
        'class OrphanTest < ActiveSupport::TestCase' "  test 'passes' do" '    assert true' \
        '  end' 'end' >"$app/test/orphan_test.rb"
      ;;
    *) return 1 ;;
  esac
}

changed_readers() {
  local app="$1" lang="$2" lib script calls log="$WORK/changed-calls" readers
  case "$lang" in
    typescript | svelte | python | rails) readers=" format lint test " ;;
    javascript) readers=" format lint build test " ;;
    ios | shell) readers=" format lint " ;;
    *) readers=" " ;;
  esac
  lib="$(git -C "$app" rev-parse --show-toplevel)/bin/lib/deletions.sh"
  cp "$lib" "$lib.real"
  sed 's/^changed_files()/_changed_files_real()/' "$lib.real" >"$lib"
  cat >>"$lib" <<EOF

changed_files() {
  printf 'call\n' >>"$log"
  _changed_files_real "\$@"
}
EOF
  for script in format lint build test; do
    : >"$log"
    run_log leaf "$app" "$lang" "$script"
    calls="$(cat "$log")"
    case "$readers" in
      *" $script "*) assert_eq "$calls" "call" "the times $lang $script given no path read changed_files" ;;
      *) assert_eq "$calls" "" "the times $lang $script given no path read changed_files" ;;
    esac
  done
  mv "$lib.real" "$lib"
}

listing_counter() {
  local dir="$WORK/listing-counter" real
  if [ ! -x "$dir/git" ]; then
    real="$(command -v git)"
    mkdir -p "$dir"
    cat >"$dir/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
  *" diff "*) printf 'diff\n' >>"\$LISTING_LOG" ;;
  *" ls-files -z --others --exclude-standard -- . "*) printf 'others\n' >>"\$LISTING_LOG" ;;
esac
exec "$real" "\$@"
EOF
    chmod +x "$dir/git"
  fi
  printf '%s\n' "$dir"
}

mode_file_of() {
  case "$1" in
    typescript | javascript | svelte) printf '%s\n' package.json ;;
    python) printf '%s\n' pyproject.toml ;;
    rails) printf '%s\n' Gemfile ;;
    rust) printf '%s\n' Cargo.toml ;;
    ios) printf '%s\n' Package.swift ;;
    shell) printf '%s\n' notes ;;
  esac
}

language_sections typescript same_checks sentinels ci_plants node_warnings changed changed_files changed_ci
