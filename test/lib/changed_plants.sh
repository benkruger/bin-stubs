#!/usr/bin/env bash

section_changed_plants() {
  local lang="$1" repo app
  committed_app
  case "$lang" in
    python)
      python_outside_src "$app" "$repo"
      printf 'def add(a: int, b: int) -> int:\n    return b + a\n' >"$app/add.py"
      expect_ok leaf "$app" "$lang" changed
      grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang changed missed a source outside src/"
      python_inside_src "$app" "$repo"
      ;;
    rails)
      rails_system_tests "$app"
      expect_ok leaf "$app" "$lang" changed
      rm -r "$app/test/system" "$app/test/fixtures" "$app/test/dummy"
      mkdir -p "$app/lib"
      printf '%s\n' '# frozen_string_literal: true' '' 'module Lonely' 'end' >"$app/lib/lonely.rb"
      expect_fail leaf "$app" "$lang" changed
      grep -qF "no mirrored test for lib/lonely.rb → test/lib/lonely_test.rb" "${LAST_LOG}" ||
        die "$lang changed passed a lib/ source with no twin"
      rm -r "${app:?}/lib"
      rails_cut_short "$app" changed
      ;;
  esac
}
