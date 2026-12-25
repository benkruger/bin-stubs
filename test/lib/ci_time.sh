#!/usr/bin/env bash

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
  timed_repo "$repo" long "mini app"
  printf '%s\n' '#!/usr/bin/env bash' "printf '%s:%s\n' \"\$1\" \"\$5\" >>'$WORK/judged'" >"$repo/bin/_ci-timeout"
  for row in "2|long:mini_app+suite,mini app:long+suite," "long|long:suite," "only|long:alone," \
    "apps|long:mini_app,mini app:long," "1|long:mini_app+suite@1,mini app:long+suite@1,"; do
    IFS='|' read -r ran want <<<"$row"
    : >"$WORK/judged"
    printf '# Notes %s\n' "$ran" >"$repo/long/notes.md"
    [ "$ran" = long ] || cp "$repo/long/notes.md" "$repo/mini app/notes.md"
    case "$ran" in
      long) expect_ok "$repo/bin/ci" --jobs 2 ;;
      only) expect_ok "$repo/bin/ci" long --jobs 1 ;;
      apps) expect_ok "$repo/bin/ci" long "mini app" --jobs 2 ;;
      *) expect_ok "$repo/bin/ci" --jobs "$ran" ;;
    esac
    assert_eq "$(tr '\n' ',' <"$WORK/judged")" "$want" "the company of a run given $ran"
  done
}
