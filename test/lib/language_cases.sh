#!/usr/bin/env bash

load gate language node_sources seeds seeds_svelte

orphan_test() {
  local app="$1" lang="$2"
  case "$lang" in
    typescript)
      ORPHAN=tests/ghost.test.ts
      idle_test ghost 1 >"$app/$ORPHAN"
      ;;
    javascript)
      ORPHAN=tests/ghost.test.js
      printf '%s\n' 'import test from "node:test";' '' 'test("ghost", () => {});' >"$app/$ORPHAN"
      ;;
    rails)
      ORPHAN=test/models/ghost_test.rb
      printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class GhostTest < ActiveSupport::TestCase' \
        "  test 'ghost' do" '    assert_equal 1, 1' '  end' 'end' >"$app/$ORPHAN"
      ;;
    shell)
      ORPHAN=test/ghost_test.sh
      printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$app/$ORPHAN"
      chmod +x "$app/$ORPHAN"
      ;;
    *) return 1 ;;
  esac
}

empty_twin() {
  local app="$1" lang="$2" twin body
  case "$lang" in
    javascript) twin=tests/index.test.js body='import "../src/index.js";' ;;
    python) twin=tests/test_add.py body='import add' ;;
    rails) twin=test/models/add_test.rb body="require 'test_helper'" ;;
    *) return 0 ;;
  esac
  cp "$app/$twin" "$WORK/twin.keep"
  printf '%s\n' "$body" >"$app/$twin"
  expect_fail leaf "$app" "$lang" test "$twin"
  grep -qxF "bin/test: $twin holds no test" "${LAST_LOG}" || die "$lang test passed a twin with no test in it"
  mv "$WORK/twin.keep" "$app/$twin"
}

section_strays() {
  local lang="$1" app
  committed_app
  mkdir "$app/docs"
  printf 'notes\n' >"$app/docs/notes.txt"
  expect_fail leaf "$app" "$lang" test docs
  grep -qE "^bin/test: docs holds no (shell )?source or test$" "${LAST_LOG}" || die "$lang test passed a folder with nothing to test"
  rm -r "$app/docs"
  if [ "$lang" != shell ]; then
    expect_fail leaf "$app" "$lang" test nosuch
    grep -q "nosuch" "${LAST_LOG}" || die "$lang test did not name a mistyped test"
  fi
  empty_twin "$app" "$lang"
  if orphan_test "$app" "$lang"; then
    expect_fail leaf "$app" "$lang" test "$ORPHAN"
    grep -qF "bin/test: no source for test $ORPHAN" "${LAST_LOG}" || die "$lang test passed a test with no source"
    [ "$lang" != shell ] || expect_fail leaf "$app" "$lang" test --all
    grep -qF "no source for test $ORPHAN" "${LAST_LOG}" || die "$lang test --all passed a test with no source"
    rm "$app/$ORPHAN"
  fi
  case "$lang" in
    typescript) vitest_strays "$app" ;;
    rails) rails_strays "$app" ;;
    shell)
      mkdir -p "$app/tools" "$app/test/tools"
      printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo go' | tee "$app/tools/go" >"$app/test/tools/go_test.sh"
      chmod +x "$app/tools/go" "$app/test/tools/go_test.sh"
      expect_ok leaf "$app" "$lang" test tools
      grep -qxF "bin/test: 1 passed" "${LAST_LOG}" || die "shell test given a folder of scripts did not run their test"
      ;;
    python)
      mv "$app/tests" "$WORK/tests.keep"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: no tests/ directory" "${LAST_LOG}" || die "python test passed an app with no tests"
      ;;
  esac
}

vitest_strays() {
  local app="$1"
  idle_test stray 1 >"$app/src/stray.test.ts"
  expect_fail leaf "$app" typescript test src/stray.test.ts
  grep -qF "bin/test: src/stray.test.ts is not a twin test" "${LAST_LOG}" || die "typescript test passed a test outside tests/"
  rm "$app/src/stray.test.ts"
  printf 'export default { test: { setupFiles: ["./src/setup.ts"], coverage: { include: ["src/add.ts"] } } };\n' \
    >"$app/vitest.config.ts"
  printf 'export {};\n' >"$app/src/setup.ts"
  idle_test setup 1 >"$app/tests/setup.test.ts"
  expect_ok leaf "$app" typescript test --all
  doubling "$app/src/double.ts"
  doubling_twin "$app/tests/double.test.ts" "../src/double" typescript
  expect_fail leaf "$app" typescript test --all
  grep -qxF "bin/test: src/double.ts has no coverage row (need 100%)" "${LAST_LOG}" ||
    die "typescript test passed a source its Vitest config leaves out"
}

rails_strays() {
  local app="$1"
  printf '\n' >>"$app/app/models/add.rb"
  printf '\n' >>"$app/test/models/add_test.rb"
  expect_ok leaf "$app" rails test
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "rails test did not hold the changed source to the bar"
  mkdir -p "$app/script"
  printf '%s\n' '# frozen_string_literal: true' '' 'class StrayTest < ActiveSupport::TestCase' 'end' >"$app/script/stray_test.rb"
  expect_fail leaf "$app" rails test
  grep -q "script/stray_test.rb" "${LAST_LOG}" || die "rails test passed a changed test outside test/"
}

section_docs() {
  local lang="$1" app
  committed_app
  printf 'notes\n' >"$app/guide.md"
  git -C "$app" add guide.md
  git -C "$app" commit -q -m guide
  printf '# Guide\n' >"$app/guide.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed did not run its steps on a changed document"
  if [ "$lang" = shell ]; then
    printf '[ "$#" -eq 0 ]\n' >>"$app/test/run"
    expect_ok leaf "$app" "$lang" ci --changed
    return 0
  fi
  rm "$app/guide.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[1/4] format ✓" "${LAST_LOG}" || die "$lang ci --changed did not run its steps on a deleted document"
}

says() {
  local want="$1" what="$2"
  shift 2
  run_log "$@"
  [ "${LAST_RC}" -ne 0 ] || die "$what passed"
  grep -qF "$want" "${LAST_LOG}" || die "$what did not say \"$want\": $(cat "${LAST_LOG}")"
}

toolchain_probe() {
  CI="" FLOW_CHECKED_APP="" NVM_DIR="$WORK/no-nvm" bash -c 'set -euo pipefail; . "$1"; "$2" "$3"' _ \
    "$BIN_STUBS/bin/_$1/lib/toolchain.sh" "$2" "$3"
}

saying() {
  mkdir -p "${1%/*}"
  printf '%s\n' '#!/usr/bin/env bash' "${@:2}" >"$1"
  chmod +x "$1"
}

kinds_of() {
  git init -q "$1"
  bash -c 'cd "$1" || exit; . "$2"; shift 2; for path in "$@"; do
    if is_test "$path"; then echo "$path test"; elif is_source "$path"; then echo "$path source"; else echo "$path neither"; fi; done' _ "$@"
}
