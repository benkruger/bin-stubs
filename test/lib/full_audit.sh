#!/usr/bin/env bash

AUDIT_SKILL=".claude/skills/full-audit"

audited_repo() {
  local repo
  repo="$(new_repo)"
  mkdir -p "$repo/bin/_python" "$repo/tests/lib" "$repo/test/lib" "$repo/$AUDIT_SKILL"
  cat >"$repo/bin/tool" <<'PLANT'
#!/usr/bin/env bash
used() { echo hi; }
idle() { die "used by $(used)"; }
by_name_all() { warn "never idle"; }
used
"by_name_$1"
layer() {
  used "$@"
}
layer
PLANT
  cat >"$repo/bin/_python/ci" <<'PLANT'
#!/usr/bin/env bash
tally() { used "$1"; }
by_name_one() { used "$1"; }
by_name_two() { used one; }
used || tally
PLANT
  printf '%s\n' '#!/usr/bin/env bash' 'tally() { echo hi; }' >"$repo/bin/tally"
  printf '%s\n' '#!/usr/bin/env bash' 'test_twice() { used; }' >"$repo/test/lib/twice.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'echo hi' >"$repo/bin/twice"
  printf '%s\n' 'sub lonely { return 1 }' >"$repo/tests/lib/lists.pl"
  printf '%s\n' '#!/usr/bin/env bash' "cat <<'EOF'" 'planted() { echo hi; }' 'EOF' >"$repo/test/lib/plant.sh"
  printf '%s\n' 'def made(): ...' >"$repo/made.py"
  printf '%s\n' 'made.py linguist-generated' >>"$repo/.gitattributes"
  printf '%s\n' 'version = 1' >"$repo/uv.lock"
  printf '%s\n' '<svg/>' >"$repo/logo.svg"
  printf 'GIF\0' >"$repo/logo.gif"
  cat >"$repo/README.md" <<'PLANT'
# Tool

- **It never fails.**
  `bin/ci; always` fails a bad file; the rest pass. It runs
  twice.

```bash
never read
```

Nothing here.
PLANT
  printf '%s\n' '- A settled finding.' >"$repo/.claude/not-a-bug.md"
  printf '%s\n' '- A settled finding.' >"$repo/$AUDIT_SKILL/not-a-bug.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m audited
  printf '%s\n' "$repo"
}

copy_finder() {
  mkdir -p "$WORK/jscpd"
  cat >"$WORK/jscpd/jscpd" <<'EOF'
#!/usr/bin/env bash
while [ "$1" != --output ]; do shift; done
printf '%s' '{"duplicates": [{"firstFile": {"name": "bin/tool", "startLoc": {"line": 1}, "endLoc": {"line": 9}},
  "secondFile": {"name": "bin/twice", "startLoc": {"line": 2}, "endLoc": {"line": 10}}}]}' >"$2/jscpd-report.json"
EOF
  chmod +x "$WORK/jscpd/jscpd"
  printf '%s\n' "$WORK/jscpd"
}

test_audit_items() {
  say "the audit lists every item to answer, and answers those a script can"
  local repo finder check
  repo="$(audited_repo)"
  finder="$(copy_finder)"
  PATH="/usr/bin:/bin" run_log "$BIN_STUBS/$AUDIT_SKILL/items" "$repo" architecture
  assert_rc 1 "a computer with no jscpd"
  grep -q "jscpd, which finds copied code, is not installed; run brew install jscpd" "${LAST_LOG}" || die "a missing jscpd was not named"
  PATH="$finder:$PATH" expect_ok "$BIN_STUBS/$AUDIT_SKILL/items" "$repo" architecture
  cat >"$WORK/want" <<'WANT'
1.1|bin/tool|1-9|copied in bin/twice:2-10
1.2|README.md|4|`bin/ci; always` fails a bad file;
1.2|README.md|4|the rest pass.
1.2|README.md|4|It runs twice.
1.3|bin/_python/ci|2|tally|pass
1.3|bin/_python/ci|3|by_name_one|pass
1.3|bin/_python/ci|4|by_name_two|pass
1.3|bin/tally|2|tally|pass
1.3|bin/tool|2|used|pass
1.3|bin/tool|3|idle|fail
1.3|bin/tool|4|by_name_all|pass
1.3|bin/tool|7|layer|pass
1.3|test/lib/twice.sh|2|test_twice|fail
1.3|tests/lib/lists.pl|1|lonely|fail
WANT
  assert_eq "$(tr '\t' '|' <"${LAST_LOG}")" "$(cat "$WORK/want")" "the Architecture items of a small repo"
  expect_ok "$BIN_STUBS/$AUDIT_SKILL/items" "$repo" simplify
  for check in 1 2 3 4 5 6; do
    printf "2.$check|%s|1|the whole file\n" .gitattributes .gitignore bin/_python/ci bin/tally bin/tool bin/twice \
      made.py test/lib/plant.sh test/lib/twice.sh tests/lib/lists.pl
  done >"$WORK/want"
  assert_eq "$(tr '\t' '|' <"${LAST_LOG}")" "$(cat "$WORK/want")" "the Simplify items of a small repo"
}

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
