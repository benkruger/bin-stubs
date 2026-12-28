#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load seeds

test_ci_time() {
  mac_only test_ci_time || return 0
  say "bin/ci records each app's time and fails a slower run"
  local repo host limits file sum row limit took want name id
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  [ -n "$host" ] || die "this machine gave bin/_ci-timeout no id"
  limits="$WORK/limits"
  run_log env PATH="$(dirname "$(command -v bash)"):/usr/bin:/bin" "$BIN_STUBS/bin/_ci-timeout" --machine
  assert_eq "$(cat "${LAST_LOG}")" "$host" "this machine's id with /usr/sbin off PATH"
  for row in "100 125 1" "100 120 0" "10 15 1" "1 5 0"; do
    read -r limit took want <<<"$row"
    printf '000000000000 1 1\n%s 1 %s\n' "$host" "$limit" >"$limits"
    run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" "$took" 1
    assert_rc "$want" "a ${took}s run against a ${limit}s line"
    [ "$want" = 0 ] || grep -qx "$host 1 $limit" "$limits" || die "a ${took}s run that failed rewrote its ${limit}s line"
  done
  grep -qx "$host 1 5" "$limits" || die "a passing run did not record its time"
  grep -qx "000000000000 1 1" "$limits" || die "a passing run changed another machine's line"
  printf 'Old-Hostname 1 40\n%s 1 10\n' "$host" >"$limits"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 12 1
  assert_eq "$(cat "$limits")" "$host 1 12" "a line keyed on a hostname after a pass"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 3 1
  assert_eq "$(cat "$limits")" "$host 1 12" "a time line after a faster pass"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 14 1
  assert_eq "$(cat "$limits")" "$host 1 14" "a time line after a faster pass and then an ordinary one"
  printf '%s 1 10\n' "$host" >"$limits"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 30 3
  grep -qx "$host 3 30" "$limits" || die "a run beside two other apps did not record its own time"
  grep -qx "$host 1 10" "$limits" || die "a run beside two other apps changed the time recorded alone"
  run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" 30 1
  assert_rc 1 "a slower run alone, beside a time recorded under more load"
  run_log "$BIN_STUBS/bin/_ci-timeout" --limit "$limits"
  assert_eq "$(cat "${LAST_LOG}")" "30" "the bound bin/commit takes from a machine's lines"
  printf '%s 3 100\n%s 1 30\n' "$host" "$host" >"$WORK/limits-first"
  run_log "$BIN_STUBS/bin/_ci-timeout" --limit "$WORK/limits-first"
  assert_eq "$(cat "${LAST_LOG}")" "100" "the bound bin/commit takes when the largest line comes first"
  for row in "box AAAA" "box-2 AAAA" "box-2 BBBB" "box NONE"; do
    read -r name id <<<"$row"
    mkdir -p "$WORK/machine-$name-$id"
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$WORK/machine-$name-$id/hostname"
    if [ "$id" = NONE ]; then
      printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$WORK/machine-$name-$id/ioreg"
    else
      printf '%s\n' '#!/usr/bin/env bash' \
        "printf '%s\n' '<?xml version=\"1.0\" encoding=\"UTF-8\"?>' '<plist version=\"1.0\"><array><dict><key>IOPlatformUUID</key><string>$id</string></dict></array></plist>'" \
        >"$WORK/machine-$name-$id/ioreg"
    fi
    chmod +x "$WORK/machine-$name-$id/hostname" "$WORK/machine-$name-$id/ioreg"
  done
  : >"$limits"
  expect_ok env PATH="$WORK/machine-box-AAAA:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 5 1
  expect_ok env PATH="$WORK/machine-box-2-AAAA:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 7 1
  assert_eq "$(wc -l <"$limits" | tr -d ' ')" "1" "one machine whose hostname gained a -2 suffix"
  expect_ok env PATH="$WORK/machine-box-2-BBBB:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 30 1
  assert_eq "$(wc -l <"$limits" | tr -d ' ')" "2" "two machines whose hostnames differ only by -2"
  grep -q " 1 30$" "$limits" || die "a second machine's run was not recorded on its own line"
  grep -qF "$host" "$limits" && die "a stubbed machine id matched this machine's"
  cp "$limits" "$WORK/limits-before"
  run_log env PATH="$WORK/machine-box-NONE:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 500 1
  assert_rc 0 "a machine with no id"
  grep -q "neither judged nor recorded" "${LAST_LOG}" || die "a machine with no id did not say its time was left alone"
  cmp -s "$limits" "$WORK/limits-before" || die "a machine with no id changed the time file"
  run_log env PATH="$WORK/machine-box-NONE:$PATH" "$BIN_STUBS/bin/_ci-timeout" --limit "$limits"
  assert_eq "$(cat "${LAST_LOG}")" "" "the bound bin/commit takes on a machine with no id"
  repo="$(new_repo)"
  printf '%s 1 10\n' "$host" >"$repo/.ci-timeout"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$repo/.ci-timeout" 3 1
  grep -qx "$host 1 10" "$repo/.ci-timeout" || die "a pass on main rewrote its time line"

  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/python"
  seed_python "$repo/python"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "app"
  git -C "$repo" switch -q -c work
  expect_ok "$repo/bin/ci" python
  file="$repo/python/.ci-timeout"
  grep -qE "^$host alone [0-9]+$" "$file" || die "a full pass did not record the app's time with what ran beside it"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "a new time file left python unchanged"
  mkdir -p "$repo/shell/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/shell/test/run"
  chmod +x "$repo/shell/test/run"
  expect_ok "$repo/bin/ci"
  printf '# Notes\n' >"$repo/python/notes.md"
  expect_ok "$repo/bin/ci" python shell --jobs 2
  grep -qE "^bin/ci: python took [0-9]+s \(limit [0-9]+ for $host when it runs alone\)$" "${LAST_LOG}" ||
    die "a run whose sibling skipped was not timed as one that ran alone"
  assert_eq "$(row_of shell "$(summary)")" "SKIP" "a sibling app nothing changed"
  grep -q " shell" "$file" && die "a run whose sibling skipped was recorded as beside it"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$repo/bin/_ci-timeout"
  printf '\nMore.\n' >>"$repo/python/notes.md"
  expect_fail "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "FAIL" "a slower run"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of python "$(summary)")" "FAIL" "the run after a slower one, which kept no sentinel to skip on"

  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  git -C "$repo" symbolic-ref HEAD refs/heads/work
  for name in slow fast; do
    mkdir -p "$repo/$name/test"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/$name/test/run"
    chmod +x "$repo/$name/test/run"
  done
  expect_ok "$repo/bin/ci" slow fast --jobs 2
  grep -qE "^$host fast [0-9]+$" "$repo/slow/.ci-timeout" || die "slow ran beside fast but was not recorded as beside it"
  grep -qE "^$host slow [0-9]+$" "$repo/fast/.ci-timeout" || die "fast ran beside slow but was not recorded as beside it"
  printf 'true\n' >>"$repo/slow/test/run"
  printf 'false\n' >>"$repo/fast/test/run"
  cp "$repo/slow/.ci-timeout" "$WORK/slow-times"
  expect_fail "$repo/bin/ci" slow fast --jobs 2
  assert_eq "$(row_of slow "$(summary)")" "PASS" "an app whose sibling failed"
  grep -qE "^bin/ci: slow took [0-9]+s, not timed: something beside it did not run in full$" "${LAST_LOG}" ||
    die "an app whose sibling failed was timed"
  cmp -s "$repo/slow/.ci-timeout" "$WORK/slow-times" || die "an app whose sibling failed had its time recorded"
}

timed_repo() {
  local repo="$1" name
  shift
  copy_bin "$repo"
  stub_suite "$repo"
  git -C "$repo" symbolic-ref HEAD refs/heads/work
  for name in "$@"; do
    mkdir -p "$repo/$name/test"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/$name/test/run"
    chmod +x "$repo/$name/test/run"
  done
}

test_ci_time_beside_suite() {
  mac_only test_ci_time_beside_suite || return 0
  say "an app first timed alone passes when the suite beside it slows it"
  local repo host jobs alone
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  repo="$(new_repo)"
  keep "$repo"
  timed_repo "$repo" api
  printf '%s\n' 'for ((tries = 0; tries < 600; tries++)); do' "  [ ! -e '$repo/.git/api-done' ] || exec rm '$repo/.git/api-done'" '  sleep 0.1' 'done' \
    'echo "the app beside the suite was not done after 60s" >&2' 'exit 1' >>"$repo/tests/run"
  printf '%s\n' 'sleep 1' "[ -e '$repo/.git/beside' ] || exit 0" 'sleep 6' "touch '$repo/.git/api-done'" >>"$repo/api/test/run"
  expect_ok "$repo/bin/ci" api
  alone="$(cat "$repo/api/.ci-timeout")"
  [[ "$alone" =~ ^$host\ alone\ [0-9]+$ ]] || die "an app run alone was not timed alone: $alone"
  touch "$repo/.git/beside"
  for jobs in 1 2; do
    printf '# Notes %s\n' "$jobs" >"$repo/api/notes.md"
    run_log "$repo/bin/ci" --jobs "$jobs"
    assert_rc 0 "an app slowed by the suite beside it, with --jobs $jobs"
    assert_eq "$(row_of suite "$(summary)")" "PASS" "the suite that ran beside the app"
    grep -qE "^$host suite [0-9]+$" "$repo/api/.ci-timeout" || die "an app beside the suite was not timed as beside it"
    grep -qxF "$alone" "$repo/api/.ci-timeout" || die "a run beside the suite changed the time taken alone"
  done
}

test_ci_time_company() {
  mac_only test_ci_time_company || return 0
  say "an app's time is held to runs with the same company, and an old line still holds it"
  local repo host limits="$WORK/limits" row lines load company took want after ran
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  for row in "suite=12|1|suite|26|1|suite=12" "suite=12|2|suite|26|1|suite=12" "suite=30|1|alone|26|0|suite=30,alone=26" \
    "mini=12|1|suite|26|0|mini=12,suite=26" "1=12|1|suite|26|1|1=12" "1=12|1|suite|14|0|1=12,suite=14" \
    "1=12|2|suite|26|0|1=12,suite=26" "1=12,suite=30|1|suite|33|0|1=12,suite=33" "1=40,suite=12|1|suite|26|1|1=40,suite=12" \
    "a+suite=40|1|suite|26|0|a+suite=40,suite=26" "a+suite=40|1|suite|60|1|a+suite=40" "a+suite=40|1|alone|60|1|a+suite=40" \
    "a+b+suite=60,a+suite=40|1|suite|60|1|a+b+suite=60,a+suite=40" "ab+suite=12|1|a+suite|26|0|ab+suite=12,a+suite=26" \
    "a+suite@2=12|1|suite|26|0|a+suite@2=12,suite=26" "a+suite=12|1|suite@1|26|0|a+suite=12,suite@1=26"; do
    IFS='|' read -r lines load company took want after <<<"$row"
    printf '%s\n' "$lines" | tr ',=' '\n ' | sed "s/^/$host /" >"$limits"
    run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" "$took" "$load" "$company"
    assert_rc "$want" "a ${took}s run beside $company against $lines"
    assert_eq "$(sed "s/^$host //" "$limits" | tr ' \n' '=,')" "$after," "the lines after a ${took}s run beside $company against $lines"
  done
  repo="$(new_repo)"
  keep "$repo"
  timed_repo "$repo" long mini
  printf '%s\n' '#!/usr/bin/env bash' "printf '%s:%s\n' \"\$1\" \"\$5\" >>'$WORK/judged'" >"$repo/bin/_ci-timeout"
  for row in "2|long:mini+suite,mini:long+suite," "long|long:suite," "only|long:alone," \
    "apps|long:mini,mini:long," "1|long:mini+suite@1,mini:long+suite@1,"; do
    IFS='|' read -r ran want <<<"$row"
    : >"$WORK/judged"
    printf '# Notes %s\n' "$ran" >"$repo/long/notes.md"
    [ "$ran" = long ] || cp "$repo/long/notes.md" "$repo/mini/notes.md"
    case "$ran" in
      long) expect_ok "$repo/bin/ci" --jobs 2 ;;
      only) expect_ok "$repo/bin/ci" long --jobs 1 ;;
      apps) expect_ok "$repo/bin/ci" long mini --jobs 2 ;;
      *) expect_ok "$repo/bin/ci" --jobs "$ran" ;;
    esac
    assert_eq "$(tr '\n' ',' <"$WORK/judged")" "$want" "the company of a run given $ran"
  done
}

run_tests test_ci_time test_ci_time_beside_suite test_ci_time_company
