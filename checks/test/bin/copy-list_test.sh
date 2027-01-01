#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load copy_list

copy_list_tree() {
  local repo="$1" dir
  for dir in bin python/bin python/tests/bin rust/bin local/bin checks/bin checks/test python/.claude/rules .claude/rules .claude/hooks \
    .claude/skills/tune-ci/notes .claude/skills/prime data; do
    mkdir -p "$repo/$dir"
  done
  printf '# Prime\n' >"$repo/.claude/skills/prime/SKILL.md"
  cp "$BIN_STUBS/bin/copy-list" "$repo/bin/copy-list"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/bin/ci"
  for dir in python/bin/ci python/bin/lint python/tests/bin/ci_test.sh rust/bin/ci rust/bin/lint local/bin/ci checks/bin/ci checks/test/run \
    .claude/hooks/require-bin bin/migrate python/bin/migrate; do
    cp "$repo/bin/ci" "$repo/$dir"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'OUTPUT_DIRS=(dist .venv)' >"$repo/checks/bin/guards"
  chmod +x "$repo"/{bin/ci,bin/migrate,python/bin/ci,python/bin/lint,python/bin/migrate,rust/bin/ci,rust/bin/lint} "$repo"/checks/{bin/ci,bin/guards,test/run} \
    "$repo/.claude/hooks/require-bin"
  printf '# Skill\n' >"$repo/.claude/skills/tune-ci/SKILL.md"
  printf '# More\n' >"$repo/.claude/skills/tune-ci/notes/more.md"
  printf '%s\n' '{"permissions":{"allow":["Bash(bin/*)"],"deny":["Bash(git commit *)"]},"hooks":{}}' >"$repo/.claude/settings.json"
  printf '# Rule\n' >"$repo/.claude/rules/work-loop.md"
  printf '# Own\n' >"$repo/.claude/rules/bin-stubs-own.md"
  printf '# Python\n' >"$repo/python/.claude/rules/python-standards.md"
  printf '# Data\n' >"$repo/.claude/rules/data-standards.md"
  printf 'SELECT 1;\n' >"$repo/data/release.sql"
  printf '# Readme\n' | tee "$repo/README.md" >"$repo/python/README.md"
  printf 'check\n' >"$repo/checks/pin"
  rm "$repo/.gitattributes"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m tree
}

copy_list_rows() {
  sed 1d "${LAST_LOG}" | cut -f 2-
}

test_copy_list() {
  say "bin/copy-list prints every file a repo gets, with its hash, and fails a file nothing places"
  local repo tab want sum own lang guarded settled
  tab="$(printf '\t')"
  repo="$(new_repo)"
  keep "$repo"
  copy_list_tree "$repo"

  expect_ok "$repo/bin/copy-list"
  grep -qxE 'bin-stubs [0-9a-f]{12}' <(sed -n 1p "${LAST_LOG}") || die "the list's first line names no commit: $(sed -n 1p "${LAST_LOG}")"
  want="$(printf '%s\n' \
    "x${tab}every${tab}.claude/hooks/require-bin${tab}.claude/hooks/require-bin" \
    "-${tab}data${tab}.claude/rules/data-standards.md${tab}.claude/rules/data-standards.md" \
    "-${tab}python${tab}.claude/rules/python-standards.md${tab}python/.claude/rules/python-standards.md" \
    "-${tab}every${tab}.claude/rules/work-loop.md${tab}.claude/rules/work-loop.md" \
    "-${tab}every${tab}.claude/skills/tune-ci/SKILL.md${tab}.claude/skills/tune-ci/SKILL.md" \
    "-${tab}every${tab}.claude/skills/tune-ci/notes/more.md${tab}.claude/skills/tune-ci/notes/more.md" \
    "x${tab}every${tab}bin/ci${tab}bin/ci" \
    "x${tab}data${tab}bin/migrate${tab}bin/migrate" \
    "x${tab}every${tab}checks/bin/ci${tab}checks/bin/ci" \
    "x${tab}every${tab}checks/bin/guards${tab}checks/bin/guards" \
    "x${tab}python${tab}python/bin/ci${tab}python/bin/ci" \
    "x${tab}python${tab}python/bin/lint${tab}python/bin/lint" \
    "x${tab}python${tab}python/bin/migrate${tab}python/bin/migrate" \
    "x${tab}rust${tab}rust/bin/ci${tab}rust/bin/ci" \
    "x${tab}rust${tab}rust/bin/lint${tab}rust/bin/lint")"
  assert_eq "$(copy_list_rows)" "$want" "the list of a small tree"
  sum="$(shasum -a 256 "$repo/checks/bin/guards")"
  grep -q "^${sum%% *}${tab}x${tab}every${tab}checks/bin/guards${tab}" "${LAST_LOG}" || die "the list holds the wrong hash for checks/bin/guards"

  expect_ok "$repo/bin/copy-list" python data
  assert_eq "$(copy_list_rows)" "$(grep -v "${tab}rust${tab}" <<<"$want")" "the list for a Python repo with a data folder"
  expect_ok "$repo/bin/copy-list" python
  assert_eq "$(copy_list_rows)" "$(grep -vE "${tab}(rust|data)${tab}|/migrate$" <<<"$want")" "the list for a Python repo with none"
  run_log "$repo/bin/copy-list" cobol
  assert_rc 2 "bin/copy-list for a language it has no scripts for"
  assert_eq "$(cat "${LAST_LOG}")" \
    "usage: bin/copy-list [--settings | --attributes | --ignore] [name...]; the names are python rust data" "what it said"

  guarded="$(printf '%s\n' .claude/hooks/require-bin '.claude/skills/tune-ci/**' bin/ci bin/migrate \
    checks/bin/ci checks/bin/guards python/bin/ci python/bin/lint python/bin/migrate rust/bin/ci rust/bin/lint)"
  expect_ok "$repo/bin/copy-list" --attributes
  assert_eq "$(cat "${LAST_LOG}")" "${guarded//$'\n'/ linguist-vendored$'\n'} linguist-vendored" \
    "the lines a repo's .gitattributes must hold"
  expect_ok "$repo/bin/copy-list" --ignore
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "dist/ .venv/ .worktrees/ " "the lines a repo's .gitignore must hold"
  expect_ok "$repo/bin/copy-list" --settings python
  assert_eq "$(jq -c 'del(.permissions.deny, .permissions.ask)' "${LAST_LOG}")" '{"permissions":{"allow":["Bash(bin/*)"]},"hooks":{}}' \
    "what a repo's settings hold beside their denies and asks"
  assert_eq "$(jq -r '.permissions.ask[]' "${LAST_LOG}")" \
    "$(printf 'Edit(/%s/**)\n' bin '.worktrees/*/bin' '*/bin' '.worktrees/*/*/bin')" "the edits a repo's settings must ask about"
  want="$(
    printf 'Bash(git commit *)\n'
    printf '%s\n' "$guarded" checks/copy-list .gitattributes .claude/settings.json .claude/settings.local.json |
      grep -vE '^rust/|/migrate$' |
      sed -e 'p' -e 's|^|.worktrees/*/|' | sed -e 's|^|Edit(/|' -e 's|$|)|'
  )"
  assert_eq "$(jq -r '.permissions.deny[]' "${LAST_LOG}")" "$want" "the edits a repo's settings must deny"

  printf 'changed\n' >>"$repo/README.md"
  expect_ok "$repo/bin/copy-list"
  grep -qxE 'bin-stubs [0-9a-f]{12}' <(sed -n 1p "${LAST_LOG}") || die "a change to a file no repo gets marked the list changed"
  printf 'changed\n' >>"$repo/bin/ci"
  expect_ok "$repo/bin/copy-list"
  grep -qxE 'bin-stubs [0-9a-f]{12} changed' <(sed -n 1p "${LAST_LOG}") || die "a change to a file repos get did not mark the list changed"

  rm "$repo/README.md"
  expect_ok "$repo/bin/copy-list"
  git -C "$repo" checkout -q -- README.md

  mkdir "$repo/docs"
  printf 'notes\n' >"$repo/docs/notes.md"
  run_log "$repo/bin/copy-list"
  assert_rc 1 "bin/copy-list with a file nothing places"
  assert_eq "$(cat "${LAST_LOG}")" "bin/copy-list: docs/notes.md: nothing says whether repos get it" "what it printed"
  rm -r "$repo/docs"
  mkdir -p "$repo/rust/.claude/rules"
  printf '# Rust\n' >"$repo/rust/.claude/rules/python-standards.md"
  run_log "$repo/bin/copy-list"
  assert_rc 1 "bin/copy-list with two files for one path"
  assert_eq "$(cat "${LAST_LOG}")" "bin/copy-list: two files land at .claude/rules/python-standards.md" "what it printed"

  expect_ok "$BIN_STUBS/bin/copy-list"
  own="$(cut -f 5 "${LAST_LOG}" | grep -E '^(checks/(test/|[^/]*$)|local/|bin/copy-list$|README\.md$|\.claude/rules/bin-stubs-|\.claude/skills/prime/)' || true)"
  assert_eq "$own" "" "bin-stubs's own files in the list"
  settled="$(cut -f 3,4 "${LAST_LOG}" | grep 'not-a-bug' || true)"
  assert_eq "$settled" "every${tab}.claude/skills/full-audit/not-a-bug.md" \
    "the lists of settled findings a repo gets, its own .claude/not-a-bug.md left alone"
  for settled in 'not-a-bug.md` in this skill' '.claude/not-a-bug.md'; do
    grep -qF "$settled" "$BIN_STUBS/.claude/skills/full-audit/SKILL.md" || die "the full-audit skill does not name $settled"
  done
  if grep -l "not-a-bug" "$BIN_STUBS"/.claude/skills/full-audit/*-brief.md; then
    die "a brief tells its auditor about the settled findings"
  fi
  for lang in "${LANGUAGES[@]}"; do
    grep -q "${tab}${lang}${tab}${lang}/bin/ci${tab}" "${LAST_LOG}" || die "the list holds no $lang bin/ci"
    grep -q "${tab}${lang}${tab}.claude/rules/${lang}-standards.md${tab}${lang}/.claude/rules/" "${LAST_LOG}" ||
      die "the list holds no $lang standards rule"
  done
}

prime_copy_command() {
  local skill="$1" from="$2" repo="$3" block
  block="$(awk '
    /^ *```bash$/ { on = 1; body = ""; next }
    /^ *```$/ { if (on && body ~ /copy-list/) printf "%s", body; on = 0; next }
    on { sub(/^   /, ""); body = body $0 "\n" }
  ' "$skill")"
  block="${block//<B>/$from}"
  block="${block//<W>\/clone/$repo}"
  printf '%s' "${block//<languages>/shell}"
}

prime_copy_tree() {
  (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort)
}

test_prime_copy() {
  say "the copy command in the prime skill gives a repo the files the list names, as shipped"
  local skill="$BIN_STUBS/.claude/skills/prime/SKILL.md" repo twin short command
  repo="$(new_repo)"
  keep "$repo"
  command="$(prime_copy_command "$skill" "$BIN_STUBS" "$repo")"
  [ -n "$command" ] || die "the prime skill holds no copy command"
  case "$command" in *'<'[A-Z]'>'*) die "the copy command names a folder the test does not fill in: $command" ;; esac
  expect_ok bash -c "$command"
  assert_eq "$(copy_list_guard "$repo")" "" "what the guards say of the files the skill's command copied"
  [ ! -e "$repo/python" ] || die "the skill's command gave a shell repo another language's scripts"

  twin="$(new_repo)"
  copy_listed "$twin" . shell
  assert_eq "$(prime_copy_tree "$repo")" "$(prime_copy_tree "$twin")" "the files the skill's command copied"
  assert_eq "$(sed 1d "$repo/checks/copy-list")" "$(sed 1d "$twin/checks/copy-list")" "the list the skill's command wrote"

  short="$(new_repo)"
  cat >"$WORK/planted-skill.md" <<'EOF'
```bash
mkdir -p "<W>/clone/checks"
"<B>/bin/copy-list" <languages> >"<W>/clone/checks/copy-list"
while IFS=$'\t' read -r sum mode group target source; do
  [ -n "$source" ] || continue
  [ "$target" != bin/ci ] || continue
  mkdir -p "<W>/clone/$(dirname "$target")"
  cp -p "<B>/$source" "<W>/clone/$target"
done <"<W>/clone/checks/copy-list"
chmod -x "<W>/clone/bin/query"
```
EOF
  expect_ok bash -c "$(prime_copy_command "$WORK/planted-skill.md" "$BIN_STUBS" "$short")"
  assert_eq "$(copy_list_guard "$short")" "$(printf 'guards: %s; prime this repo again\n' \
    "bin/ci: missing" "bin/query: not executable")" "what the guards say of a copy command that skips a file and drops a mode"
}

run_tests test_copy_list test_prime_copy
