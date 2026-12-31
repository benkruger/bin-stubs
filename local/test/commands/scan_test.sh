#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_scan() {
  say "scan searches the repo it is run in"
  local repo args parts
  repo="$(empty_repo)"
  printf 'needle here\n' >"$repo/notes.txt"
  mkdir "$repo/deep"
  save "$repo" "add the needle"
  expect_ok at "$repo/deep" scan refs needle
  grep -q "notes.txt:1:needle here" "$LAST_LOG" || die "scan refs missed the match"
  grep -q "add the needle" "$LAST_LOG" || die "scan refs missed the commit"
  expect_ok at "$repo" scan log --oneline
  grep -q "add the needle" "$LAST_LOG" || die "scan log missed the commit"
  mkdir "$repo/.hidden"
  printf 'needle here\n' | tee "$repo/.hidden/sew.md" >"$repo/.git/needle.md"
  for args in "-l --sort path needle" "-l --sort path -g * -- needle"; do
    read -ra parts <<<"$args"
    expect_ok at "$repo" scan grep "${parts[@]}"
    assert_eq "$(tr '\n' ' ' <"$LAST_LOG")" ".hidden/sew.md notes.txt " "the files scan grep $args searched"
  done
  run_log at "$repo" scan grep needle - < <(printf 'one needle\n')
  assert_eq "$(cat "$LAST_LOG")" "one needle" "what scan grep found in piped text"
  expect_ok at "$repo" scan files
  assert_eq "$(cat "$LAST_LOG")" "notes.txt" "the files scan files listed"
}

test_scan_refuses() {
  say "scan refuses a wrong command, and an option that runs a program or writes a file"
  local repo args parts
  repo="$(empty_repo)"
  for args in sideways refs; do
    run_log at "$repo" scan "$args"
    assert_rc 2 "scan $args"
    grep -q "usage: scan" "$LAST_LOG" || die "scan $args printed no usage"
  done
  for args in "log -1 --output=$WORK/out" "grep --pre $WORK/marker needle"; do
    read -ra parts <<<"$args"
    run_log at "$repo" scan "${parts[@]}"
    assert_rc 2 "scan $args"
    grep -q "runs a program or writes a file" "$LAST_LOG" || die "scan ran: $args"
  done
  mkdir "$WORK/tools"
  ln -s "$(command -v git)" "$WORK/tools/git"
  run_log at "$repo" env PATH="$WORK/tools:/bin" "$(command -v bash)" "$LOCAL/commands/scan" grep needle
  assert_eq "$(cat "$LAST_LOG")" "scan grep: ripgrep (rg) not installed" "scan grep with no rg"
}

run_tests test_scan test_scan_refuses
