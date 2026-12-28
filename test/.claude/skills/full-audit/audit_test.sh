#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load audit

audit_in() {
  local repo="$1" finder="$2"
  shift 2
  (cd "$repo" && PATH="$finder:$PATH" BIN_TMP_HOME="$WORK/home" "$BIN_STUBS/$AUDIT_SKILL/audit" "$@")
}

answer_parts() {
  local part
  for part in "$1"/parts/*/; do
    awk -F '\t' -v word="$2" '$6 == "?" { print $1 "\t" word "\t" $3 ":" $4 " decides it" }' "$part/items.tsv" >"$part/answers.tsv"
  done
}

test_audit_rounds() {
  say "an audit is split into parts, and shows a file not read, the findings of three audits and an answer left out"
  local repo finder one two three form asked
  repo="$(audited_repo)"
  finder="$(copy_finder)"
  for form in "" "prepare 1 2" "unread $WORK/one" "sweep $WORK/one"; do
    IFS=' ' read -ra form <<<"$form"
    run_log audit_in "$repo" "$finder" ${form[@]+"${form[@]}"}
    assert_rc 2 "audit ${form[*]-}"
  done
  run_log audit_in "$repo" "$finder" prepare nothing
  assert_rc 1 "a step with no rubric"
  AUDIT_PART_LINES=20 expect_ok audit_in "$repo" "$finder" prepare
  one="$(sed 's/: commit .*//' "${LAST_LOG}")"
  [[ "$one" == "$WORK/home/kept/audit."* ]] || die "the audit's folder is outside the branch's: $one"
  grep -qE "^$one: commit [0-9a-f]+, 14 files, 68 items, parts 1 to [0-9]$" "${LAST_LOG}" || die "the audit did not say what it prepared"
  cat "$one"/parts/*/files.txt | LC_ALL=C sort | cmp - <(cut -f 1 "$one/sizes.tsv") || die "a file is not in exactly one part"
  assert_eq "$(find "$one/src" -name not-a-bug.md)" "" "the settled findings an auditor sees"
  assert_eq "$(cut -f 3 "$one/items.tsv" | grep -c made.py)" 0 "the items of a generated file"

  jq -Rc --arg src "$one/src/" 'split("\t") | {type: "user", toolUseResult: {file:
    {filePath: ($src + .[0]), startLine: 1, numLines: (.[1] | tonumber)}}}' "$one/sizes.tsv" >"$WORK/reads"
  expect_ok audit_in "$repo" "$finder" unread "$one" "$WORK/reads"
  grep -v "README.md" "$WORK/reads" >"$WORK/fewer"
  run_log audit_in "$repo" "$finder" unread "$one" "$WORK/fewer"
  assert_rc 1 "a file no agent read"
  grep -qx "part [0-9]: README.md: read 0 of 11 lines" "${LAST_LOG}" || die "a file no agent read was not named"
  answer_parts "$one" fail
  expect_ok audit_in "$repo" "$finder" report "$one"
  grep -qx "| 1.3 Every part is used | 10 | 3 |" "${LAST_LOG}" || die "the report did not count the findings of a check"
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
1 of 54 items have a finding in some audits and none in others" "three audits side by side"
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
