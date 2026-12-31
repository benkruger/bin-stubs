#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../harness/suite.sh"
load audit

audit_in() {
  local repo="$1" finder="$2"
  shift 2
  (cd "$repo" && PATH="$finder:$BIN_STUBS/local/commands:$PATH" "$BIN_STUBS/$AUDIT_SKILL/audit" "$@")
}

answer_parts() {
  local part
  for part in "$1"/parts/*/; do
    awk -F '\t' -v word="$2" '$6 == "?" { print $1 "\t" word "\t" $3 ":" $4 " decides it" }' "$part/items.tsv" >"$part/answers.tsv"
  done
}

test_audit_rounds() {
  say "an audit is split into parts, and shows a file not read, the findings of three audits and an answer left out"
  local repo finder one two three form asked part
  repo="$(audited_repo)"
  finder="$(copy_finder)"
  for form in "" "prepare 1 2" "read $WORK/one" "sweep $WORK/one"; do
    IFS=' ' read -ra form <<<"$form"
    run_log audit_in "$repo" "$finder" ${form[@]+"${form[@]}"}
    assert_rc 2 "audit ${form[*]-}"
  done
  run_log audit_in "$repo" "$finder" prepare nothing
  assert_rc 1 "a step with no rubric"
  AUDIT_PART_LINES=20 expect_ok audit_in "$repo" "$finder" prepare
  one="$(sed 's/: commit .*//' "${LAST_LOG}")"
  litter "${one%/main/kept/*}"
  [[ "$one" == */"${repo##*/}"-*/main/kept/scratch.* ]] || die "the audit's folder is outside the branch's: $one"
  grep -qE "^$one: commit [0-9a-f]+, 17 files, 70 items, parts 1 to [0-9]$" "${LAST_LOG}" || die "the audit did not say what it prepared"
  cat "$one"/parts/*/files.txt | LC_ALL=C sort | cmp - <(cut -f 1 "$one/sizes.tsv") || die "a file is not in exactly one part"
  assert_eq "$(find "$one/src" -name not-a-bug.md)" "" "the settled findings an auditor sees"
  assert_eq "$(cut -f 3 "$one/items.tsv" | grep -c made.py)" 0 "the items of a generated file"

  run_log audit_in "$repo" "$finder" read "$one" 99
  assert_rc 1 "a part the audit does not have"
  for part in "$one"/parts/*; do
    part="${part##*/}"
    : >"$WORK/read.$part"
    until grep -qx "== That was the last of part $part." "$WORK/read.$part"; do
      run_log audit_in "$repo" "$finder" unread "$one"
      assert_rc 1 "an audit whose files are not all handed out"
      grep -q "^part $part: .*: handed out [0-9]* of [0-9]* lines$" "${LAST_LOG}" || die "a file not handed out in full was not named"
      AUDIT_PIECE_CHARS=100 expect_ok audit_in "$repo" "$finder" read "$one" "$part"
      cat "${LAST_LOG}" >>"$WORK/read.$part"
    done
  done
  expect_ok audit_in "$repo" "$finder" unread "$one"
  grep -qx "0 of 17 files were not handed out in full" "${LAST_LOG}" || die "files handed out in full were named"
  assert_eq "$(cat "$WORK"/read.* | grep -cE "^[0-9]+$(printf '\t')")" \
    "$(awk -F '\t' '{ lines += $2 } END { print lines }' "$one/sizes.tsv")" "the lines the pieces hold"
  grep -qx "== README.md, from line 1" "$WORK"/read.* || die "a piece does not name its file"
  answer_parts "$one" fail
  expect_ok audit_in "$repo" "$finder" report "$one"
  grep -qx "| 1.2 Every part is used | 10 | 3 |" "${LAST_LOG}" || die "the report did not count the findings of a check"
  grep -q "idle" "$one/findings.tsv" || die "a finding was not listed"

  expect_ok audit_in "$repo" "$finder" prepare simplify
  one="$(sed 's/: commit .*//' "${LAST_LOG}")"
  assert_eq "$(cut -f 2 "$one/items.tsv" | cut -d . -f 1 | sort -u)" 2 "the steps asked when one is named"
  assert_eq "$(ls "$one/rubrics")" simplify.md "the rubrics an auditor of one step sees"
  two="$WORK/two"
  three="$WORK/three"
  answer_parts "$one" pass
  cp -R "$one" "$two"
  cp -R "$one" "$three"
  expect_ok audit_in "$repo" "$finder" compare "$one" "$two" "$three"
  asked="$(awk -F '\t' '$2 == "2.1" && $3 == "bin/tool" { print $1 }' "$two/items.tsv")"
  awk -F '\t' -v asked="$asked" '$1 != asked { print; next }
    { print asked "\tfail\tnothing calls it\t3\tdelete idle"; print asked "\tfail\tone line does it\t7\tcall used" }' \
    "$two/parts/1/answers.tsv" >"$WORK/found"
  cp "$WORK/found" "$two/parts/1/answers.tsv"
  run_log audit_in "$repo" "$finder" compare "$one" "$two" "$three"
  assert_rc 1 "a finding one audit of three has"
  assert_eq "$(cat "${LAST_LOG}")" "2.1 bin/tool the whole file
    audit 1: pass, line 1: bin/tool:1 decides it
    audit 2: fail, line 3: nothing calls it; change: delete idle
    audit 2: fail, line 7: one line does it; change: call used
    audit 3: pass, line 1: bin/tool:1 decides it
1 of 55 items have a finding in some audits and none in others" "three audits side by side"
  expect_ok audit_in "$repo" "$finder" report "$two"
  grep -qx "| 2.1 What can we delete or shorten, with everything still working? | 9 | 2 |" "${LAST_LOG}" ||
    die "the report did not count both findings of one file"

  grep -v "^- Fix: " "$one/rubrics/simplify.md" >"$WORK/unfixable"
  cp "$WORK/unfixable" "$one/rubrics/simplify.md"
  run_log audit_in "$repo" "$finder" report "$one"
  assert_rc 1 "a check that names no fix"
  grep -qxF "the rubric: 2.1 needs a \`Wrong today\` line and a \`Fix\` line" "${LAST_LOG}" || die "a check that names no fix was not named"
  : >"$two/parts/1/answers.tsv"
  run_log audit_in "$repo" "$finder" report "$two"
  assert_rc 1 "an audit with an answer left out"
  grep -q "has no answer$" "${LAST_LOG}" || die "an item with no answer was not named"
  printf 'more\n' >>"$two/items.tsv"
  run_log audit_in "$repo" "$finder" compare "$one" "$two" "$three"
  assert_rc 1 "three audits of different code"
}

run_tests test_audit_rounds
