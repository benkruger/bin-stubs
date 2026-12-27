#!/usr/bin/env bash

AUDIT_SKILL=".claude/skills/full-audit"

audited_repo() {
  local repo
  repo="$(new_repo)"
  mkdir -p "$repo/bin" "$repo/tests/lib" "$repo/test/lib" "$repo/$AUDIT_SKILL"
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
case "$1" in
  --fast) layer ;;
esac
[ "$1" = --slow ] || die "no ${SPEED:-speed}"
awk '{ n++ }
  END { print n }' python
PLANT
  mkdir -p "$repo/bin/_python"
  cat >"$repo/bin/_python/ci" <<'PLANT'
#!/usr/bin/env bash
tally() { used "$1"; }
by_name_one() { used "$1"; }
by_name_two() { used one; }
used || used
used || used
used || used
used || used
used || used
used || used
used || used
used || used
used || tally
PLANT
  printf '%s\n' '#!/usr/bin/env bash' 'tally() { echo hi; }' >"$repo/bin/tally"
  printf '%s\n' '{' '  "deny": [' '    "Bash(rm *)"' '  ]' '}' >"$repo/.claude/settings.json"
  printf '%s\n' '#!/usr/bin/env bash' 'test_twice() { used; }' >"$repo/test/lib/twice.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'echo hi' >"$repo/bin/twice"
  printf '%s\n' 'sub lonely { return 1 }' >"$repo/tests/lib/lists.pl"
  printf '%s\n' '#!/usr/bin/env bash' "cat <<'EOF'" 'planted() { echo hi; }' 'EOF' >"$repo/test/lib/plant.sh"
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
  local repo finder
  repo="$(audited_repo)"
  finder="$(copy_finder)"
  PATH="/usr/bin:/bin" run_log "$BIN_STUBS/$AUDIT_SKILL/items" "$repo"
  assert_rc 1 "a computer with no jscpd"
  grep -q "jscpd, which finds copied code, is not installed; run brew install jscpd" "${LAST_LOG}" || die "a missing jscpd was not named"
  PATH="$finder:$PATH" expect_ok "$BIN_STUBS/$AUDIT_SKILL/items" "$repo"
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
2.1|bin/tool|11|the option --fast
2.1|bin/tool|13|the setting SPEED
2.1|bin/tool|13|the option --slow
2.2|bin/_python/ci|5|outside a function: branches on lines 5 6 7 8 9 10 11 12
2.2|bin/_python/ci|13|outside a function: branches on lines 13
2.2|bin/tool|11|outside a function: branches on lines 11 13
2.2|test/lib/twice.sh|2|the test test_twice
2.3|bin/tool|14|awk '{ n++ }
2.3|tests/lib/lists.pl|1|the whole file
2.4|bin/_python/ci|2|tally|pass
2.4|bin/_python/ci|3|by_name_one|pass
2.4|bin/_python/ci|4|by_name_two|pass
2.4|bin/tally|2|tally|pass
2.4|bin/tool|2|used|pass
2.4|bin/tool|3|idle|pass
2.4|bin/tool|4|by_name_all|pass
2.4|bin/tool|7|layer|fail
2.4|test/lib/twice.sh|2|test_twice|fail
2.4|tests/lib/lists.pl|1|lonely|pass
2.5|.claude/settings.json|3|"Bash(rm *)"
2.5|bin/tool|3|die "used by $(used)"; }
2.5|bin/tool|13|die "no ${SPEED:-speed}"
2.6|bin/tool|15|END { print n }' python
WANT
  assert_eq "$(tr '\t' '|' <"${LAST_LOG}")" "$(cat "$WORK/want")" "the items of a small repo"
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
  say "an audit is split into parts, and shows a file not read, an answer that changed and one left out"
  local repo finder one two form
  repo="$(audited_repo)"
  finder="$(copy_finder)"
  for form in "" "prepare 1 2" "unread $WORK/one" "sweep $WORK/one"; do
    IFS=' ' read -ra form <<<"$form"
    run_log audit_in "$repo" "$finder" ${form[@]+"${form[@]}"}
    assert_rc 2 "audit ${form[*]-}"
  done
  run_log audit_in "$repo" "$finder" prepare 99
  assert_rc 1 "an area the rubric lacks"
  expect_ok audit_in "$repo" "$finder" prepare 2
  one="$(sed 's/: commit .*//' "${LAST_LOG}")"
  assert_eq "$(cut -f 2 "$one/items.tsv" | cut -d . -f 1 | sort -u)" 2 "the areas asked when one is named"
  AUDIT_PART_LINES=20 expect_ok audit_in "$repo" "$finder" prepare
  one="$(sed 's/: commit .*//' "${LAST_LOG}")"
  [[ "$one" == "$WORK/home/kept/audit."* ]] || die "the audit's folder is outside the branch's: $one"
  grep -qE "^$one: commit [0-9a-f]+, 11 files, 37 items, parts 1 to [0-9]$" "${LAST_LOG}" || die "the audit did not say what it prepared"
  cat "$one"/parts/*/files.txt | LC_ALL=C sort | cmp - <(cut -f 1 "$one/sizes.tsv") || die "a file is not in exactly one part"
  assert_eq "$(find "$one/src" -name not-a-bug.md)" "" "the settled findings an auditor sees"

  jq -Rc --arg src "$one/src/" 'split("\t") | {type: "user", toolUseResult: {file:
    {filePath: ($src + .[0]), startLine: 1, numLines: (.[1] | tonumber)}}}' "$one/sizes.tsv" >"$WORK/reads"
  expect_ok audit_in "$repo" "$finder" unread "$one" "$WORK/reads"
  grep -v "README.md" "$WORK/reads" >"$WORK/fewer"
  run_log audit_in "$repo" "$finder" unread "$one" "$WORK/fewer"
  assert_rc 1 "a file no agent read"
  grep -qx "part [0-9]: README.md: read 0 of 11 lines" "${LAST_LOG}" || die "a file no agent read was not named"

  expect_ok audit_in "$repo" "$finder" prepare
  two="$(sed 's/: commit .*//' "${LAST_LOG}")"
  answer_parts "$one" pass
  answer_parts "$two" pass
  expect_ok audit_in "$repo" "$finder" compare "$one" "$two"
  answer_parts "$two" fail
  run_log audit_in "$repo" "$finder" compare "$one" "$two"
  assert_rc 1 "two audits that differ"
  grep -qx "    fail: README.md:4 decides it" "${LAST_LOG}" || die "an answer that changed was not shown with its proof"
  expect_ok audit_in "$repo" "$finder" report "$two"
  grep -qx "| 1.3 Every part is used | 10 | 3 |" "${LAST_LOG}" || die "the report did not count the findings of a check"
  grep -q "idle" "$two/findings.tsv" || die "a finding was not listed"
  grep -v "^- Fix: " "$one/rubric.md" >"$WORK/unfixable"
  cp "$WORK/unfixable" "$one/rubric.md"
  run_log audit_in "$repo" "$finder" report "$one"
  assert_rc 1 "a check that names no fix"
  grep -qxF "rubric.md: 1.3 needs a \`Wrong today\` line and a \`Fix\` line" "${LAST_LOG}" || die "a check that names no fix was not named"
  : >"$two/parts/1/answers.tsv"
  run_log audit_in "$repo" "$finder" report "$two"
  assert_rc 1 "an audit with an answer left out"
  grep -q "has no answer$" "${LAST_LOG}" || die "an item with no answer was not named"
  printf 'more\n' >>"$two/items.tsv"
  run_log audit_in "$repo" "$finder" compare "$one" "$two"
  assert_rc 1 "two audits of different code"
}
