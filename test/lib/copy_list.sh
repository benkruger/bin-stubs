#!/usr/bin/env bash

copy_list_tree() {
  local repo="$1" dir
  for dir in bin/_python bin/_rust bin/lib tests test python/.claude/rules .claude/rules checks .claude/hooks \
    .claude/skills/tune-ci/notes .claude/skills/prime; do
    mkdir -p "$repo/$dir"
  done
  printf '# Prime\n' >"$repo/.claude/skills/prime/SKILL.md"
  cp "$BIN_STUBS/bin/copy-list" "$repo/bin/copy-list"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/bin/ci"
  for dir in bin/_python/lint bin/_rust/lint tests/run test/run .claude/hooks/require-bin; do
    cp "$repo/bin/ci" "$repo/$dir"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'OUTPUT_DIRS=(dist .venv)' >"$repo/tests/guards"
  chmod +x "$repo/bin/ci" "$repo/bin/_python/lint" "$repo/bin/_rust/lint" "$repo/tests/run" "$repo/test/run" \
    "$repo/.claude/hooks/require-bin" "$repo/tests/guards"
  printf '# Skill\n' >"$repo/.claude/skills/tune-ci/SKILL.md"
  printf '# More\n' >"$repo/.claude/skills/tune-ci/notes/more.md"
  printf '%s\n' '{"permissions":{"allow":["Bash(bin/*)"],"deny":["Bash(git commit *)"]},"hooks":{}}' >"$repo/.claude/settings.json"
  printf 'helper\n' >"$repo/bin/lib/tmp.sh"
  printf '# Rule\n' >"$repo/.claude/rules/work-loop.md"
  printf '# Own\n' >"$repo/.claude/rules/bin-stubs-own.md"
  printf '# Python\n' >"$repo/python/.claude/rules/python-standards.md"
  printf '# Readme\n' >"$repo/README.md"
  printf 'check\n' >"$repo/checks/pin"
  rm "$repo/.gitattributes"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m tree
}

copy_list_guard() {
  run_log "$1/tests/guards"
  grep -E "prime this repo again|tests/copy-list" "${LAST_LOG}" || true
}

test_guards_copy_list() {
  say "guards fail a file from bin-stubs that changed, is missing or lost its executable bit"
  local repo again="prime this repo again" stray="not in tests/copy-list; bin/_<language>/ holds only bin-stubs's files"
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^(tests/(guards$|lib/)|bin/lib/(tmp|cpus|newest)\.sh$|bin/ci$|bin/_shell/(ci|lint)$)'
  assert_eq "$(copy_list_guard "$repo")" "" "a repo holding bin-stubs's files as shipped"

  cp "$repo/.gitignore" "$WORK/ignore.keep"
  printf 'lib/\n' >>"$repo/.gitignore"
  copy_list_guard "$repo" >/dev/null
  grep -qxF "guards: bin/lib/cpus.sh: git ignores it, so a clone would lack it; narrow the .gitignore line that covers it" "${LAST_LOG}" ||
    die "guards passed a file of bin-stubs's that git ignores"
  mv "$WORK/ignore.keep" "$repo/.gitignore"

  printf 'echo changed\n' >>"$repo/bin/ci"
  rm "$repo/bin/_shell/lint"
  chmod -x "$repo/bin/_shell/ci"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/bin/_shell/extra"
  assert_eq "$(copy_list_guard "$repo")" "$(printf 'guards: %s\n' \
    "bin/_shell/ci: not executable; $again" \
    "bin/_shell/lint: missing; $again" \
    "bin/ci: differs from the copy bin-stubs shipped; $again" \
    "bin/_shell/extra: $stray")" "planted copies"

  rm "$repo/tests/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "guards: tests/copy-list: missing; $again" "a repo with no list"
  cp "$BIN_STUBS/bin/copy-list" "$repo/bin/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "" "a repo that holds bin/copy-list, as bin-stubs does"
  rm "$repo/bin/copy-list"
  printf 'bin-stubs today\nnot a line\n' >"$repo/tests/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "$(printf 'guards: %s\n' \
    "tests/copy-list: its first line names no bin-stubs commit; $again" \
    "tests/copy-list: line 2 is not a line bin-stubs wrote; $again" \
    "tests/copy-list: names no file; $again" \
    "bin/_shell/ci: $stray" \
    "bin/_shell/extra: $stray")" "a list bin-stubs did not write"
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
    "-${tab}python${tab}.claude/rules/python-standards.md${tab}python/.claude/rules/python-standards.md" \
    "-${tab}every${tab}.claude/rules/work-loop.md${tab}.claude/rules/work-loop.md" \
    "-${tab}every${tab}.claude/skills/tune-ci/SKILL.md${tab}.claude/skills/tune-ci/SKILL.md" \
    "-${tab}every${tab}.claude/skills/tune-ci/notes/more.md${tab}.claude/skills/tune-ci/notes/more.md" \
    "x${tab}python${tab}bin/_python/lint${tab}bin/_python/lint" \
    "x${tab}rust${tab}bin/_rust/lint${tab}bin/_rust/lint" \
    "x${tab}every${tab}bin/ci${tab}bin/ci" \
    "-${tab}every${tab}bin/lib/tmp.sh${tab}bin/lib/tmp.sh" \
    "x${tab}every${tab}tests/guards${tab}tests/guards" \
    "x${tab}every${tab}tests/run${tab}tests/run")"
  assert_eq "$(copy_list_rows)" "$want" "the list of a small tree"
  sum="$(shasum -a 256 "$repo/bin/lib/tmp.sh")"
  grep -q "^${sum%% *}${tab}-${tab}every${tab}bin/lib/tmp.sh${tab}" "${LAST_LOG}" || die "the list holds the wrong hash for bin/lib/tmp.sh"

  expect_ok "$repo/bin/copy-list" python
  assert_eq "$(copy_list_rows)" "$(grep -v "${tab}rust${tab}" <<<"$want")" "the list for a Python repo"
  run_log "$repo/bin/copy-list" cobol
  assert_rc 2 "bin/copy-list for a language it has no scripts for"
  assert_eq "$(cat "${LAST_LOG}")" \
    "usage: bin/copy-list [--settings | --attributes | --ignore] [language...]; the languages are python rust" "what it said"

  guarded="$(printf '%s\n' .claude/hooks/require-bin '.claude/skills/tune-ci/**' 'bin/_*/**' bin/ci bin/lib/tmp.sh \
    tests/guards tests/run)"
  expect_ok "$repo/bin/copy-list" --attributes
  assert_eq "$(cat "${LAST_LOG}")" "${guarded//$'\n'/ linguist-vendored$'\n'} linguist-vendored" \
    "the lines a repo's .gitattributes must hold"
  expect_ok "$repo/bin/copy-list" --ignore
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "dist/ .venv/ .worktrees/ " "the lines a repo's .gitignore must hold"
  expect_ok "$repo/bin/copy-list" --settings python
  assert_eq "$(jq -c 'del(.permissions.deny)' "${LAST_LOG}")" '{"permissions":{"allow":["Bash(bin/*)"]},"hooks":{}}' \
    "what a repo's settings hold beside their denies"
  want="$(
    printf 'Bash(git commit *)\n'
    printf '%s\n' "$guarded" tests/copy-list .gitattributes .claude/settings.json .claude/settings.local.json |
      sed -e 'p' -e 's|^|.worktrees/*/|' | sed -e 's|^|Edit(/|' -e 's|$|)|'
  )"
  assert_eq "$(jq -r '.permissions.deny[]' "${LAST_LOG}")" "$want" "the edits a repo's settings must deny"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/tests/guards"
  run_log "$repo/bin/copy-list" --ignore
  assert_rc 1 "bin/copy-list --ignore with guards that name no output folders"
  assert_eq "$(cat "${LAST_LOG}")" "bin/copy-list: tests/guards names no OUTPUT_DIRS" "what it printed"
  printf '%s\n' '#!/usr/bin/env bash' 'OUTPUT_DIRS=(dist .venv)' >"$repo/tests/guards"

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
  own="$(cut -f 5 "${LAST_LOG}" | grep -E '^(test/|checks/|bin/(copy-list|survey)$|README\.md$|\.claude/rules/bin-stubs-|\.claude/skills/prime/)' || true)"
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
  for lang in "$BIN_STUBS"/bin/_*/; do
    lang="${lang%/}"
    lang="${lang##*/_}"
    grep -q "${tab}${lang}${tab}bin/_${lang}/ci${tab}" "${LAST_LOG}" || die "the list holds no $lang bin/ci"
    grep -q "${tab}${lang}${tab}.claude/rules/${lang}-standards.md${tab}${lang}/.claude/rules/" "${LAST_LOG}" ||
      die "the list holds no $lang standards rule"
  done
}
