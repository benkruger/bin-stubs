#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

refused_option() {
  local lang="$1"
  shift
  run_log env APP_DIR="$WORK/app" "$BIN_STUBS/bin/_$lang/test" "$@"
  assert_rc 2 "$lang bin/test $*"
  grep -q "leaves tests out; name the test to run instead" "${LAST_LOG}" ||
    die "$lang bin/test $* did not say it leaves tests out"
}

passed_option() {
  local lang="$1"
  shift
  (refuse_left_out "$lang" "$@") || die "$lang bin/test refused $*"
}

test_left_out() {
  say "bin/test refuses an option that leaves tests out, in every language"
  local lang
  mkdir -p "$WORK/app"
  # shellcheck source=../../bin/lib/test-options.sh
  . "$BIN_STUBS/bin/lib/test-options.sh"
  refused_option python --ignore tests/test_a.py
  refused_option python --deselect=tests/test_a.py::test_a
  refused_option python --ignore-glob '*slow*'
  refused_option python -k 'not slow'
  refused_option rails --exclude slow
  refused_option rust -- --skip slow
  refused_option rust --exclude core
  refused_option javascript --test-skip-pattern slow
  for lang in typescript svelte; do
    refused_option "$lang" --exclude 'tests/**'
    refused_option "$lang" --shard=1/2
    passed_option "$lang" --project unit
    passed_option "$lang" -t 'does not skip'
  done
  refused_option ios --skip SlowTests
  refused_option ios --disable-xctest
  refused_option ios -skip-testing:AppTests/SlowTests
  passed_option python -k not_found tests/test_a.py
  passed_option python -k 'a or b' -m slow -x
  passed_option python --maxfail 1 --tb short
  passed_option rails -n test_adds --seed 1
  passed_option rails --skip E
  passed_option rust -p core -- --test-threads 1 adds
  passed_option javascript --test-name-pattern skip
  passed_option ios --filter SkipTests --skip-build
  passed_option ios -only-testing:AppTests
  split_arguments python --all tests/test_a.py -- -x --all web
  assert_eq "$SPLIT_ALL|${SPLIT_WORDS[*]}|${SPLIT_OPTIONS[*]}" "1|tests/test_a.py|-x --all web" "arguments split at --"
  split_arguments rails -- --all
  assert_eq "$SPLIT_ALL|${SPLIT_OPTIONS[*]}" "0|--all" "an --all after --"
  runner_options rust rs --all src/a.rs adds -- --test-threads 1
  assert_eq "${RUNNER_OPTIONS[*]}" "adds -- --test-threads 1" "what a runner that takes no file is given"
}

run_tests test_left_out
