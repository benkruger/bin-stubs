#!/usr/bin/env bash

AUDIT_SKILL=".claude/skills/full-audit"

audited_repo() {
  local repo name
  repo="$(new_repo)"
  mkdir -p "$repo/bin/_rust" "$repo/bin/lib" "$repo/tests/lib" "$repo/test/lib" "$repo/.claude/hooks" "$repo/$AUDIT_SKILL"
  printf '%s\n' '{"permissions": {"deny": ["Bash(git stash *)"]}}' >"$repo/.claude/settings.json"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "Blocked: use bin/test." >&2' 'echo "Blocked: this cannot be checked." >&2' \
    >"$repo/.claude/hooks/guard"
  cat >"$repo/bin/tool" <<'PLANT'
#!/usr/bin/env bash
BANNED="npm yarn"
HOME_DIR="$HOME"
ONE="npm"
used() { echo "$BANNED"; }
idle() { die "used by $(used)"; }
by_name_all() { warn "never idle"; }
used
"by_name_$1"
PLANT
  printf '%s\n' '#!/usr/bin/env bash' 'ls bin/_python' >"$repo/bin/_rust/lint"
  printf '%s\n' 'languages="python rust"' >"$repo/bin/lib/apps.sh"
  printf '%s\n' 'echo rust' >"$repo/bin/lib/shared.sh"
  for name in python ruby rust swift svelte; do
    printf 'echo %s\n' "$name" >"$repo/tests/lib/$name.sh"
  done
  cat >"$repo/tests/lib/lists.pl" <<'PLANT'
my $tools = qr/npm|yarn/;
my %BAD = map { $_ => 1 } qw(npm yarn);
NAMES = %w[npm yarn]
sub lonely { return 1 }
PLANT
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
  "secondFile": {"name": "bin/_rust/lint", "startLoc": {"line": 2}, "endLoc": {"line": 10}}}]}' >"$2/jscpd-report.json"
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
  assert_eq "$(grep -c '^1\.2' "${LAST_LOG}")" 11 "the scripts that ship"
  cat >"$WORK/want" <<'WANT'
1.1|bin/_rust/lint|2-10|copied in bin/tool:1-9
1.3|bin/tool|2|BANNED
1.3|tests/lib/lists.pl|1|$tools
1.3|tests/lib/lists.pl|2|%BAD
1.3|tests/lib/lists.pl|3|NAMES
1.4|.claude/hooks/guard|2|use bin/test." >&2
1.4|.claude/hooks/guard|3|this cannot be checked." >&2|reader
1.4|.claude/settings.json|1|Bash(git stash *)
1.5|README.md|4|`bin/ci; always` fails a bad file;
1.5|README.md|4|the rest pass.
1.5|README.md|4|It runs twice.
1.6|bin/tool|5|used|pass
1.6|bin/tool|6|idle|fail
1.6|bin/tool|7|by_name_all|pass
1.6|tests/lib/lists.pl|4|lonely|fail
1.7|bin/_rust/lint|1|python:2|fail
1.7|bin/lib/shared.sh|1|rust:1|fail
WANT
  assert_eq "$(grep -v '^1\.2' "${LAST_LOG}" | grep -v 'names no other language' | tr '\t' '|')" "$(cat "$WORK/want")" \
    "the items of a small repo"
}

audit_in() {
  local repo="$1" finder="$2"
  shift 2
  (cd "$repo" && PATH="$finder:$PATH" "$BIN_STUBS/$AUDIT_SKILL/audit" "$@")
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
  one="$(cd "$WORK" && pwd -P)/one"
  two="${one%one}two"
  for form in "" "unread $one" "sweep $one"; do
    IFS=' ' read -ra form <<<"$form"
    run_log audit_in "$repo" "$finder" ${form[@]+"${form[@]}"}
    assert_rc 2 "audit ${form[*]-}"
  done
  AUDIT_PART_LINES=20 expect_ok audit_in "$repo" "$finder" prepare "$one"
  grep -qE "^$one: commit [0-9a-f]+, 16 files, 36 items, parts 1 to 6$" "${LAST_LOG}" || die "the audit did not say what it prepared"
  cat "$one"/parts/*/files.txt | LC_ALL=C sort | cmp - <(cut -f 1 "$one/sizes.tsv") || die "a file is not in exactly one part"
  assert_eq "$(find "$one/src" -name not-a-bug.md)" "" "the settled findings an auditor sees"
  run_log audit_in "$repo" "$finder" prepare "$one"
  assert_rc 1 "an audit folder that is there already"

  jq -Rc --arg src "$one/src/" 'split("\t") | {type: "user", toolUseResult: {file:
    {filePath: ($src + .[0]), startLine: 1, numLines: (.[1] | tonumber)}}}' "$one/sizes.tsv" >"$WORK/reads"
  expect_ok audit_in "$repo" "$finder" unread "$one" "$WORK/reads"
  grep -v "README.md" "$WORK/reads" >"$WORK/fewer"
  run_log audit_in "$repo" "$finder" unread "$one" "$WORK/fewer"
  assert_rc 1 "a file no agent read"
  grep -qx "part [0-9]: README.md: read 0 of 11 lines" "${LAST_LOG}" || die "a file no agent read was not named"

  expect_ok audit_in "$repo" "$finder" prepare "$two"
  answer_parts "$one" pass
  answer_parts "$two" pass
  expect_ok audit_in "$repo" "$finder" compare "$one" "$two"
  answer_parts "$two" fail
  run_log audit_in "$repo" "$finder" compare "$one" "$two"
  assert_rc 1 "two audits that differ"
  grep -qx "    fail: README.md:4 decides it" "${LAST_LOG}" || die "an answer that changed was not shown with its proof"
  expect_ok audit_in "$repo" "$finder" report "$two"
  grep -qx "| 1.6 Every part is used | 4 | 2 |" "${LAST_LOG}" || die "the report did not count the findings of a check"
  grep -q "idle" "$two/findings.tsv" || die "a finding was not listed"
  : >"$two/parts/1/answers.tsv"
  run_log audit_in "$repo" "$finder" report "$two"
  assert_rc 1 "an audit with an answer left out"
  grep -q "has no answer$" "${LAST_LOG}" || die "an item with no answer was not named"
  printf 'more\n' >>"$two/items.tsv"
  run_log audit_in "$repo" "$finder" compare "$one" "$two"
  assert_rc 1 "two audits of different code"
}
