#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load knobs language language_cases seeds test_plants twins

meeting_twins() {
  local name
  for name in aa zz; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$app/$name"
    chmod +x "$app/$name"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "for _ in \$(seq 1 100); do" \
    "  [ ! -e \"$1\" ] || exit 0" '  sleep 0.1' 'done' 'exit 1' >"$app/test/aa_test.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ": >\"$1\"" >"$app/test/zz_test.sh"
  chmod +x "$app/test/aa_test.sh" "$app/test/zz_test.sh"
}

test_knob_files() {
  say "shell bin/test takes test files at once from its knob"
  local lang=shell repo app stub="$WORK/one-cpu"
  fresh_app
  fake_cpus "$stub" 1
  meeting_twins "$WORK/last-started"
  expect_ok on_cpus "$stub" BIN_KNOB_FILES=2 APP_DIR="$app" "$repo/bin/_shell/test" --all
}

test_shell_shared_folder() {
  say "shell bin/test hands every twin of a run one shared folder and removes it after"
  local lang=shell repo app record="$WORK/shared-seen" name
  fresh_app
  for name in one two; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$app/$name"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "[ -d \"\$BIN_TEST_SHARED\" ]" \
      "printf '%s\n' \"\$BIN_TEST_SHARED\" >>\"$record\"" >"$app/test/${name}_test.sh"
    chmod +x "$app/$name" "$app/test/${name}_test.sh"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "cat \"\$BIN_TEST_SHARED/sources\" >\"$record.sources\"" \
    >"$app/test/run"
  chmod +x "$app/test/run"
  expect_ok leaf "$app" "$lang" test --all
  assert_eq "$(wc -l <"$record" | tr -d ' ')" 2 "the twins that saw a shared folder"
  assert_eq "$(sort -u "$record" | wc -l | tr -d ' ')" 1 "the shared folders the twins saw"
  [ ! -e "$(head -n 1 "$record")" ] || die "shell bin/test left the twins' shared folder behind"
  assert_eq "$(cat "$record.sources")" --all "the scripts test/run is told a run of every test covers"
  expect_ok leaf "$app" "$lang" test test/one_test.sh two test/run
  assert_eq "$(cat "$record.sources")" $'one\ntwo' "the scripts test/run is told a run of two tests covers"
}

test_shell_free_slot() {
  say "shell bin/test starts the next twin as soon as any running one ends"
  local lang=shell repo app stub="$WORK/two-cpus"
  fresh_app
  fake_cpus "$stub" 2
  meeting_twins "$WORK/last-started"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
}

timed_twin() {
  printf '%s\n' '#!/usr/bin/env bash' "echo $2" >"$1/$2"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "echo $2 >>\"$3\"" "${@:4}" >"$1/test/$2_test.sh"
  chmod +x "$1/$2" "$1/test/$2_test.sh"
}

test_shell_longest_first() {
  say "shell bin/test starts the twins that took longest first, by the times its last full run saved"
  local lang=shell repo app stub="$WORK/one-cpu" seen="$WORK/started" times name before tab
  tab="$(printf '\t')"
  fresh_app
  fake_cpus "$stub" 1
  times="$(git -C "$app" rev-parse --path-format=absolute --git-common-dir)/test-times"
  for name in aa mm zz; do
    timed_twin "$app" "$name" "$seen"
  done
  printf '%s\t%s\t%s\n' 9 shell test/zz_test.sh 1 shell test/aa_test.sh 7 other test/aa_test.sh >"$times"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  assert_eq "$(tr '\n' ' ' <"$seen")" "mm zz aa " "the start order: a twin with no time, then the longest"
  for name in aa add mm zz; do
    grep -qE "^[0-9]+${tab}shell${tab}test/${name}_test\.sh\$" "$times" || die "a full run saved no time for $name: $(cat "$times")"
  done
  grep -qx "7${tab}other${tab}test/aa_test.sh" "$times" || die "a full run dropped another app's time"
  assert_eq "$(wc -l <"$times" | tr -d ' ')" 5 "the lines a full run left in the times file"

  timed_twin "$app" mm "$seen" 'sleep 1.1'
  timed_twin "$app" zz "$seen" 'exit 1'
  printf '%s\t%s\t%s\n' 9 shell test/zz_test.sh >"$times"
  expect_fail on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  grep -qx "9${tab}shell${tab}test/zz_test.sh" "$times" || die "a twin that failed lost its saved time: $(cat "$times")"
  grep -qE "^[1-9][0-9]*${tab}shell${tab}test/mm_test\.sh\$" "$times" || die "a twin that slept saved no seconds: $(cat "$times")"

  before="$(cat "$times")"
  expect_ok leaf "$app" "$lang" test test/aa_test.sh
  assert_eq "$(cat "$times")" "$before" "the times file after a run of one named twin"

  rm "$app/mm" "$app/test/mm_test.sh"
  timed_twin "$app" zz "$seen"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  ! grep -q "mm_test" "$times" || die "a full run kept the time of a twin that is gone"
}

language_sections shell testbar test_plants strays docs
run_tests test_shell_shared_folder test_shell_free_slot test_shell_longest_first test_knob_files
