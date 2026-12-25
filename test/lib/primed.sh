#!/usr/bin/env bash

unprimed_line() {
  run_log "$1/bin/$2"
  assert_rc 1 "bin/$2 with $3"
  assert_eq "$(cat "${LAST_LOG}")" "bin/$2: $3; prime this repo again" "all bin/$2 printed"
}

test_dispatch_unprimed() {
  say "bin/ci fails an app whose language's scripts are missing"
  local repo phase
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^bin/' shell
  stub_suite "$repo"
  mkdir -p "$repo/tool" "$repo/web"
  seed_shell "$repo/tool"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of tool "$(summary)")" "PASS" "a shell app in a repo that holds only shell's scripts"

  printf '{}\n' >"$repo/web/package.json"
  for phase in ci lint test dependencies; do
    unprimed_line "$repo" "$phase" "web is a javascript app and bin/_javascript is missing"
  done
  rm -r "$repo/web"
  printf '[project]\nname = "root"\n' >"$repo/pyproject.toml"
  : >"$repo/main.py"
  unprimed_line "$repo" ci "the root is a python app and bin/_python is missing"
  rm "$repo/pyproject.toml"
  chmod -x "$repo/bin/_shell/lint"
  unprimed_line "$repo" lint "tool is a shell app and bin/_shell/lint is not executable"
  rm "$repo/bin/_shell/lint"
  unprimed_line "$repo" lint "tool is a shell app and bin/_shell/lint is missing"
  expect_ok "$repo/bin/build"
}

test_commit_shipped_rules() {
  say "commit does not review again a rule that arrived from bin-stubs unchanged"
  local repo msg shipped=.claude/rules/work-loop.md
  commit_setup

  commit_case
  git -C "$repo" rm -q --cached "$shipped"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "before the rule arrived"
  commit -- --no-push main "$msg"
  assert_rc 0 "a commit that adds a rule from bin-stubs as shipped"
  [ ! -s "$CLAUDE_LOG" ] || die "a rule from bin-stubs, unchanged, was reviewed again"
  git -C "$repo" ls-files --error-unmatch "$shipped" >/dev/null 2>&1 || die "the commit left the rule out"

  commit_case
  git -C "$repo" rm -q --cached "$shipped"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "before the rule arrived"
  perl -0pe 's/\n<!-- audited: [0-9a-f]{12} -->\n\z/\n- A line this repo added.\n/' "$repo/$shipped" >"$WORK/edited-rule"
  cp "$WORK/edited-rule" "$repo/$shipped"
  "$repo/bin/stamp-rules" "$repo/$shipped"
  commit -- --no-push main "$msg"
  assert_rc 0 "a commit that adds a rule from bin-stubs with a line changed"
  assert_eq "$(sessions)" "audit " "the review of a rule from bin-stubs that changed"

  commit_case
  git -C "$repo" rm -q --cached "$shipped"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q -m "before the rule arrived"
  rm "$repo/tests/copy-list"
  commit -- --no-push main "$msg"
  assert_rc 0 "a commit that adds a stamped rule in a repo with no list"
  assert_eq "$(sessions)" "audit " "the review of a new rule no list names"
}

language_findings() {
  local root="$1" list="$2" lang target hit patterns=() files=()
  while IFS= read -r lang; do
    patterns+=(-e "_$lang/")
  done < <(cut -s -f 3 "$list" | LC_ALL=C sort -u | grep -vx every)
  while IFS=$'\t' read -r _ _ _ target _; do
    case "$target" in
      bin/* | tests/* | .githooks/* | .claude/hooks/*) files+=("$target") ;;
    esac
  done <"$list"
  (cd "$root" && { grep -H -oF "${patterns[@]}" "${files[@]}" || [ "$?" -eq 1 ]; }) | LC_ALL=C sort -u |
    while IFS=: read -r target hit; do
      lang="${hit#_}"
      lang="${lang%/}"
      case "$target" in
        "bin/_$lang/"*) continue ;;
      esac
      printf '%s names bin/_%s/, which a repo with no %s app does not hold\n' "$target" "$lang" "$lang"
    done
}

test_language_alone() {
  say "no script from bin-stubs names the folder of a language it is not part of"
  local found tab plant="$WORK/alone"
  tab="$(printf '\t')"
  found="$(language_findings "$BIN_STUBS" "$LISTED")"
  [ -z "$found" ] || die "$found"
  mkdir -p "$plant/bin/_python" "$plant/bin/_rails" "$plant/tests" "$plant/.claude/rules"
  printf '%s\n' ". \"\$ROOT/bin/_rails/lib/sources.sh\"" >"$plant/bin/_python/lint"
  printf '%s\n' ". \"\$ROOT/bin/_rails/lib/sources.sh\"" >"$plant/bin/_rails/lint"
  printf '%s\n' "ls bin/_python/ bin/_*/" >"$plant/tests/guards"
  printf '%s\n' "Scripts live in bin/_python/." >"$plant/.claude/rules/gate.md"
  printf '%s\n' "bin-stubs 000000000000" "s${tab}x${tab}python${tab}bin/_python/lint${tab}bin/_python/lint" \
    "s${tab}x${tab}rails${tab}bin/_rails/lint${tab}bin/_rails/lint" "s${tab}x${tab}every${tab}tests/guards${tab}tests/guards" \
    "s${tab}-${tab}every${tab}.claude/rules/gate.md${tab}.claude/rules/gate.md" >"$plant/list"
  assert_eq "$(language_findings "$plant" "$plant/list")" "$(printf '%s\n' \
    "bin/_python/lint names bin/_rails/, which a repo with no rails app does not hold" \
    "tests/guards names bin/_python/, which a repo with no python app does not hold")" "planted scripts"
}

test_check_scripts() {
  say "a repo's own check passes with bin/ci and fails it"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  mkdir -p "$repo/checks"
  cat >"$repo/checks/probe" <<EOF
#!/usr/bin/env bash
set -euo pipefail
revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)
[[ "\$(date +%F)" < "\$revisit" ]]
[ ! -e "\${PROBE_FILE:?}" ]
EOF
  chmod +x "$repo/checks/probe"
  export PROBE_FILE="$WORK/check-probe"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the guard suite through bin/ci, with a check"
  in_run "$WORK/check-tmp" expect_ok "$repo/tests/run"
  [ -z "$(left_in "$WORK/check-tmp")" ] || die "tests/run with a check left temp files: $(left_in "$WORK/check-tmp")"
  touch "$PROBE_FILE"
  expect_fail "$repo/bin/ci"
  grep -q "checks/probe failed" "${LAST_LOG}" || die "a failing check did not fail bin/ci"
}

test_one_language() {
  say "a repo given one language's files passes bin/ci and holds no other language's"
  local repo other
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  mkdir -p "$repo/tool"
  seed_shell "$repo/tool"
  for other in "$repo"/bin/_*/; do
    assert_eq "${other#"$repo"/}" "bin/_shell/" "the language folders a shell repo holds"
  done
  assert_eq "$(cut -s -f 3 "$repo/tests/copy-list" | LC_ALL=C sort -u | tr '\n' ' ')" "every shell " "who the list's files are for"
  [ -f "$repo/.claude/rules/shell-standards.md" ] || die "a shell repo got no shell rule"
  [ ! -e "$repo/.claude/rules/python-standards.md" ] || die "a shell repo got a Python rule"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)") $(row_of tool "$(summary)")" "PASS PASS" "bin/ci in a repo that holds only shell's files"
  expect_ok "$repo/tests/run"
}

over_cap() {
  run_log "$1/tests/guards"
  sed -n 's/^guards: \(.*\): 70000 bytes, over the 65536-byte cap$/\1/p' "${LAST_LOG}" | tr '\n' ' '
}

test_generated_files() {
  say "guards hold a big file to the size cap unless the root .gitattributes marks it generated"
  local repo
  repo="$(bare_guards)"
  keep "$repo"
  mkdir -p "$repo/data" "$repo/web"
  head -c 70000 /dev/zero | tr '\0' 'a' >"$repo/data/structure.sql"
  cp "$repo/data/structure.sql" "$repo/web/schema.sql"
  cp "$repo/data/structure.sql" "$repo/data/my schema.sql"
  assert_eq "$(over_cap "$repo")" "data/my schema.sql data/structure.sql web/schema.sql " "big files nothing marks"
  printf '%s\n' 'data/structure.sql linguist-generated' 'data/my[[:space:]]schema.sql linguist-generated=true' \
    >>"$repo/.gitattributes"
  assert_eq "$(over_cap "$repo")" "web/schema.sql " "big files beside two the root .gitattributes marks generated"
  printf 'schema.sql linguist-generated\n' >"$repo/web/.gitattributes"
  assert_eq "$(over_cap "$repo")" "web/schema.sql " "a big file only its own folder's .gitattributes marks generated"
  rm "$repo/web/.gitattributes"
  printf 'data/structure.sql -linguist-generated\n' >>"$repo/.gitattributes"
  assert_eq "$(over_cap "$repo")" "data/structure.sql web/schema.sql " "a big file a later line marks as not generated"
}

unprimed_repo() {
  local d
  d="$(mktemp -d "$WORK/repo.XXXXXX")"
  git -C "$d" init -q -b main
  printf '[user]\n\temail = bin-stubs@example.com\n\tname = bin-stubs\n' >>"$d/.git/config"
  mkdir -p "$d/.claude/rules" "$d/bin"
  printf '*.log\n' >"$d/.gitignore"
  printf '# Notes\n' >"$d/notes.md"
  printf '# Own\n\nA rule this repo wrote before bin-stubs arrived.\n' >"$d/.claude/rules/own.md"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo deployed' >"$d/bin/deploy"
  chmod +x "$d/bin/deploy"
  git -C "$d" add -A
  git -C "$d" commit -q -m "before bin-stubs"
  printf '%s\n' "$d"
}

test_first_landing() {
  say "a repo's first commit of bin-stubs's files lands on main through bin/commit, bin/merge and bin/cleanup"
  local repo origin="$WORK/landing-origin.git" base
  FAKE_CLAUDE="$WORK/fake-claude"
  CLAUDE_LOG="$WORK/claude.log"
  fake_claude "$FAKE_CLAUDE"
  repo="$(unprimed_repo)"
  keep "$repo"
  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main
  base="$(git -C "$repo" rev-parse HEAD)"

  git -C "$repo" switch -q -c prime
  mv "$repo/.claude/rules/own.md" "$WORK/own.md"
  prime_repo "$repo" shell
  printf '%s\n' "$REPO_IGNORE" >>"$repo/.gitignore"
  mkdir -p "$repo/test/bin"
  cat >"$repo/test/bin/deploy_test.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ "$("$(dirname "${BASH_SOURCE[0]}")/../../bin/deploy")" = deployed ]
EOF
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/test/run"
  chmod +x "$repo/test/bin/deploy_test.sh" "$repo/test/run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)") $(row_of root "$(summary)")" "PASS PASS" "the gate's first run in the repo"
  commit -- --no-push prime "$(minted 'Add the files from bin-stubs')"
  assert_rc 0 "the first commit of bin-stubs's files, on a branch at the repo root"
  [ ! -s "$CLAUDE_LOG" ] || die "the first commit sent a rule from bin-stubs to the reviewer: $(sessions)"
  assert_eq "$(git -C "$repo" config --get core.hooksPath)" ".githooks" "the hooks path the first commit set"
  mv "$WORK/own.md" "$repo/.claude/rules/own.md"
  commit -- --no-push prime "$(minted 'Bring back this repo own rule')"
  assert_rc 0 "the commit that brings back the repo's own rule"
  assert_eq "$(sessions)" "audit " "the review of the repo's own rule"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "the commits left the root dirty: $(git -C "$repo" status --porcelain)"

  : >"$CLAUDE_LOG"
  run_log env PATH="$FAKE_CLAUDE:$PATH" FAKE_CLAUDE_LOG="$CLAUDE_LOG" "$repo/bin/merge" prime "$(minted 'Use bin-stubs')"
  assert_rc 0 "bin/merge of the branch that brought bin-stubs's files, started with the root on that branch"
  [ ! -s "$CLAUDE_LOG" ] || die "the landing reviewed a rule again: $(sessions)"
  assert_eq "$(git -C "$repo" branch --show-current)" "main" "the branch the root is on after the landing"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$repo" log -1 --format=%s)" "Use bin-stubs" "the landing's message"
  assert_eq "$(git -C "$repo" rev-parse 'HEAD^{tree}')" "$(git -C "$repo" rev-parse 'prime^{tree}')" "the landing's tree"
  assert_eq "$(git -C "$origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "the landing left the root dirty: $(git -C "$repo" status --porcelain)"
  tail -n 1 "$repo/.claude/rules/own.md" | grep -qE '^<!-- audited: [0-9a-f]{12} -->$' || die "main holds the repo's own rule unreviewed"
  assert_eq "$("$repo/bin/deploy")" "deployed" "the repo's own script after the landing"

  expect_ok "$repo/bin/cleanup" prime
  grep -qxF "bin/cleanup: removed prime" "${LAST_LOG}" || die "bin/cleanup kept the landed branch"
  expect_ok "$repo/bin/ci"
  expect_ok "$repo/bin/start" next
  [ -x "$repo/.worktrees/next/bin/ci" ] || die "the first branch after the landing holds no bin/ci"
}
