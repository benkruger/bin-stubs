#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"

test_scan() {
  say "scan"
  local repo args parts
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  printf 'needle here\n' >"$repo/notes.txt"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "add the needle"
  expect_ok "$repo/bin/scan" refs needle
  grep -q "notes.txt:1:needle here" "${LAST_LOG}" || die "scan refs missed the match"
  grep -q "add the needle" "${LAST_LOG}" || die "scan refs missed the commit"
  expect_ok "$repo/bin/scan" log --oneline
  grep -q "add the needle" "${LAST_LOG}" || die "scan log missed the commit"
  expect_ok "$repo/bin/scan" grep needle
  grep -q "needle here" "${LAST_LOG}" || die "scan grep missed the match"
  mkdir -p "$repo/.claude/rules"
  printf 'needle here\n' >"$repo/.claude/rules/sew.md"
  printf 'needle here\n' >"$repo/.git/needle.md"
  expect_ok "$repo/bin/scan" grep -l --sort path needle
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" ".claude/rules/sew.md notes.txt " "the files scan grep searched, hidden folders among them"
  expect_ok "$repo/bin/scan" grep -l --glob '*.md' needle
  assert_eq "$(cat "${LAST_LOG}")" ".claude/rules/sew.md" "the files scan grep searched for a glob"
  for args in "-l --sort path -g * needle" "-l --sort path -g * -- needle" "-l --sort path --glob=* -e needle"; do
    read -ra parts <<<"$args"
    expect_ok "$repo/bin/scan" grep "${parts[@]}"
    assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" ".claude/rules/sew.md notes.txt " "the files scan grep $args searched"
  done
  run_log "$repo/bin/scan" grep -l --glob '*.txt' needle < <(true)
  assert_eq "$(cat "${LAST_LOG}")" "notes.txt" "the files scan grep searched with its input open"
  run_log "$repo/bin/scan" grep needle - < <(printf 'one needle\n')
  assert_eq "$(cat "${LAST_LOG}")" "one needle" "what scan grep found in piped text"
  expect_ok "$repo/bin/scan" files
  grep -qx "notes.txt" "${LAST_LOG}" || die "scan files missed the file"
  expect_fail "$repo/bin/scan" sideways
  grep -q "usage: bin/scan" "${LAST_LOG}" || die "scan printed no usage"
  printf '%s\n' '#!/usr/bin/env bash' "touch \"$WORK/ran\"" "cat \"\$1\"" >"$WORK/marker"
  chmod +x "$WORK/marker"
  for args in "log -1 --output=$WORK/out" "log -1 --output $WORK/out" "log -1 -p --ext-diff" \
    "grep --pre $WORK/marker needle" "grep --pre=$WORK/marker needle"; do
    read -ra parts <<<"$args"
    run_log "$repo/bin/scan" "${parts[@]}"
    assert_rc 2 "bin/scan $args"
    grep -q "runs a program or writes a file" "${LAST_LOG}" || die "bin/scan ran: $args"
  done
  [ ! -e "$WORK/out" ] && [ ! -e "$WORK/ran" ] || die "bin/scan wrote a file or ran a program it was handed"
}

run_tests test_scan
