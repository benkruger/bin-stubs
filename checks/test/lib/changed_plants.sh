#!/usr/bin/env bash

load language plants seeds test_plants

section_changed_plants() {
  local lang="$1" repo app
  committed_app
  case "$lang" in
    python)
      python_outside_src "$app" "$repo"
      printf 'def add(a: int, b: int) -> int:\n    return b + a\n' >"$app/add.py"
      expect_ok leaf "$app" "$lang" ci --changed
      grep -qF "bin/ci: [4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed missed a source outside src/"
      grep -qF "1 passed" "${LAST_LOG}" || die "$lang ci --changed did not run the test for a source outside src/"
      ;;
    rails)
      rails_system_tests "$app"
      expect_ok leaf "$app" "$lang" ci --changed
      rm -r "$app/test/system" "$app/test/fixtures" "$app/test/dummy"
      mkdir -p "$app/lib"
      printf '%s\n' '# frozen_string_literal: true' '' 'module Lonely' 'end' >"$app/lib/lonely.rb"
      expect_fail leaf "$app" "$lang" ci --changed
      grep -qF "no mirrored test for lib/lonely.rb → test/lib/lonely_test.rb" "${LAST_LOG}" ||
        die "$lang ci --changed passed a lib/ source with no twin"
      rm -r "${app:?}/lib"
      printf '\n' >>"$app/test/models/add_test.rb"
      rails_cut_short "$app" ci --changed
      cut_short "$app" bundle "\"exec rails zeitwerk:check\") kill -KILL \"\$PPID\"; exit 1 ;; \"exec rails test \"*) exit 1" ci --changed
      grep -qF "step 'build' failed" "${LAST_LOG}" || die "$lang ci did not report its killed build step"
      ;;
  esac
}
