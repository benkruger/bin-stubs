#!/usr/bin/env bash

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
  refused_option python -vk 'fast and not(slow)'
  refused_option python '-mnot slow'
  refused_option rails --exclude slow
  refused_option rails --excl=slow
  refused_option rails -r --exclude slow
  refused_option rust -- --skip slow
  refused_option rust --exclude core
  refused_option rust --exclude-from-test core
  refused_option javascript --test-skip-pattern slow
  refused_option javascript --test-shard=1/2
  for lang in typescript svelte; do
    refused_option "$lang" --exclude 'tests/**'
    refused_option "$lang" --shard=1/2
    refused_option "$lang" --tagsFilter '!slow'
    refused_option "$lang" --tags-filter='not slow'
    refused_option "$lang" --tags-filter 'not slow'
    refused_option "$lang" --project '!e2e'
    passed_option "$lang" --project unit
    passed_option "$lang" -t exclude
    passed_option "$lang" --tagsFilter slow -t 'does not skip'
  done
  refused_option ios --skip SlowTests
  refused_option ios --disable-xctest
  refused_option ios -skip-testing:AppTests/SlowTests
  refused_option ios -skip-test-configuration Slow
  passed_option python -k not_found tests/test_a.py
  passed_option python -k 'a or b' -m slow -x
  passed_option python --maxfail 1 --tb short
  passed_option rails -n --exclude
  passed_option rails -e test --seed 1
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

test_dispatch_tool_args() {
  say "bin/test hands everything after -- to the test tool"
  local repo app args words
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/tests"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/tests/run"
  chmod +x "$repo/tests/run"
  for app in api web; do
    mkdir -p "$repo/$app/test"
    printf '%s\n' '#!/usr/bin/env bash' "echo \"ran $app with: \$*\"" >"$repo/$app/test/run"
    chmod +x "$repo/$app/test/run"
  done
  for args in "--api -- --only web" "api -- --only web" "--api -- --web --jobs none --force" "--api -- --changed ./web" \
    "api -- --all test/run"; do
    read -ra words <<<"$args"
    expect_ok "$repo/bin/test" "${words[@]}"
    grep -qxF "ran api with: -- ${args#*-- }" "${LAST_LOG}" || die "bin/test $args changed what follows --"
    grep -q "ran web" "${LAST_LOG}" && die "bin/test $args ran an app named after --"
  done
  expect_ok "$repo/bin/test" -- web
  for app in api web; do
    grep -qxF "ran $app with: -- web" "${LAST_LOG}" || die "bin/test -- web left out the $app app"
  done
  return 0
}
