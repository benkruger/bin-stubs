#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load gate knobs stopping

gate_ci() {
  gate_script "$app/bin/ci" <<'EOF'
. "$here/lib/gate.sh"
run_ci "$@"
EOF
}

gate_app() {
  local step
  gate_repo
  for step in format lint build test; do
    gate_script "$app/bin/$step" <<<"echo \"$step \$*\" >>\"$WORK/ran\"; echo 'bin/test: 3 passed'"
  done
  gate_ci
  saying "$app/bin/dependencies" "[ ! -f \"$WORK/packages\$1\" ] || { echo 'one finding' >&2; exit 1; }"
  printf 'kept\n' >"$app/kept.txt"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m app
  ran="$WORK/ran"
  : >"$ran"
}

steps_of() {
  : >"$ran"
  expect_ok "$app/bin/ci" "$@"
  LC_ALL=C sort "$ran" | tr '\n' '|'
}

test_gate() {
  say "an app's ci runs its four steps, and skips them until one of its files changes"
  local repo app ran
  gate_app
  assert_eq "$(steps_of)" "build |format |lint |test |" "the steps a ci ran"
  expect_ok "$app/bin/ci" --force
  grep -qx "bin/ci: gate green (main) — 3 passed." "${LAST_LOG}" || die "a green ci did not say so"
  assert_eq "$(steps_of)" "" "the steps a ci ran with nothing changed"
  assert_eq "$(steps_of --lint --format --fix kept.txt)" "format --fix kept.txt|lint kept.txt|" "the steps a ci given flags and a file ran"
  assert_eq "$(steps_of kept.txt)" "build |format kept.txt|lint kept.txt|test --changed kept.txt|" "the steps a ci given a file ran"
  run_log "$app/bin/ci" --al
  assert_rc 2 "a ci given a flag it does not take"
  mv "$app/bin/build" "$WORK/build.keep"
  assert_eq "$(steps_of --build)" "" "the steps a ci with no such step ran"
  mv "$WORK/build.keep" "$app/bin/build"
  printf 'new\n' >"$app/bin/lib/new.sh"
  assert_eq "$(steps_of)" "build |format |lint |test |" "the steps after one of the app's scripts changed"
}

test_gate_changed() {
  say "bin/ci --changed gives each step the changed files, and every test when one is deleted"
  local repo app ran
  gate_app
  printf 'one\n' >"$app/new.txt"
  printf '0123456789ab 5\n' >"$app/.ci-timeout"
  printf 'more\n' >>"$app/kept.txt"
  assert_eq "$(steps_of --changed)" \
    "build |format --changed kept.txt new.txt|lint --changed kept.txt new.txt|test --changed kept.txt new.txt|" "the steps a changed run ran"
  rm "$app/kept.txt"
  assert_eq "$(steps_of --changed)" "build |format --changed new.txt|lint --changed new.txt|test |" "the steps after a file was deleted"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m changed
  printf '0123456789ab 6\n' >"$app/.ci-timeout"
  assert_eq "$(steps_of --changed)" "" "the steps after only a saved time changed"
}

test_gate_scripts() {
  say "an app's test step also runs the tests of its scripts, and fails when one does"
  local repo app ran
  gate_app
  saying "$app/test/harness/run" "echo \"scripts \$*\" >>\"$ran\"" "[ ! -f \"$WORK/red\" ]"
  assert_eq "$(steps_of --test)" "scripts |test |" "the tests of a whole app"
  assert_eq "$(steps_of --test bin/lint)" "scripts bin/lint|" "the tests of one script"
  assert_eq "$(steps_of --test kept.txt)" "scripts kept.txt|test kept.txt|" "the tests of another file"
  : >"$WORK/red"
  expect_fail "$app/bin/ci" --test
}

test_gate_red() {
  say "an app's ci fails on a step that fails or warns, a missing package and a wrong toolchain"
  local repo app ran
  gate_app
  printf '%s\n' '#!/usr/bin/env bash' "toolchain_check() { [ ! -f \"$WORK/toolchain\" ]; }" >"$app/bin/lib/toolchain.sh"
  : >"$WORK/packages--check"
  expect_fail env CI="" "$app/bin/ci"
  assert_eq "$(cat "${LAST_LOG}")" "one finding
bin/ci: gate RED (main) — packages are not installed (above)." "what a ci with no packages said"
  : >"$WORK/toolchain"
  expect_fail env CI="" "$app/bin/ci"
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: gate RED (main) — the toolchain does not match its pin (above)." \
    "what a ci on another toolchain said"
  rm "$WORK/packages--check" "$WORK/toolchain"
  gate_script "$app/bin/lint" <<<$'echo "a finding"\nexit 1'
  gate_script "$app/bin/ci" <<'EOF'
. "$here/lib/gate.sh"
warned() { grep -q careful "$1"; }
run_ci "$@"
EOF
  gate_script "$app/bin/build" <<<'echo careful'
  mkdir "$WORK/progress"
  expect_fail env BIN_PROGRESS="$WORK/progress" "$app/bin/ci"
  assert_eq "$(cd "$WORK/progress" && grep . ./* | tr '\n' ' ')" \
    "./audit:✓ ./build:✗ ./format:✓ ./lint:✗ ./test:✓ " "the steps a ci with two failing steps showed"
  assert_eq "$(tail -n +2 "${LAST_LOG}")" "bin/ci: [1/4] format ✓
bin/ci: [2/4] lint ✗
bin/ci: [3/4] build ✗
bin/ci: [4/4] test ✓
a finding
bin/ci: gate RED (main) — step 'lint' failed (above).
careful
bin/ci: step 'build' printed a warning (above); a warning fails the gate
bin/ci: gate RED (main) — step 'build' failed (above)." "what a ci with two failing steps said"
  assert_eq "$(passes_of "$repo")" "" "the passes a red ci saved"
}

test_edited_run() {
  say "a file edited while the steps run saves no pass, and passes a month old go"
  local repo app ran edited
  gate_app
  for edited in "$app/kept.txt" "$app/bin/added"; do
    gate_script "$app/bin/test" <<<"[ ! -f \"$WORK/edit\" ] || date >>\"$edited\""
    : >"$WORK/edit"
    expect_ok "$app/bin/ci"
    grep -q "no sentinel: " "${LAST_LOG}" || die "a ci did not say it saved nothing"
    assert_eq "$(passes_of "$repo")" "" "the passes saved after an edit to $edited during the run"
    rm "$WORK/edit"
  done
  mkdir -p "$repo/.git/ci-passes"
  touch -t 202001010000 "$repo/.git/ci-passes/app_bin-old"
  expect_ok "$app/bin/ci"
  [[ "$(passes_of "$repo")" =~ ^\./app_bin-[0-9a-f]{40}$ ]] || die "the passes left are $(passes_of "$repo")"
}

hash_of() { helper_probe "$1" local/lib/gate.sh tree_hash; }

test_root_hash() {
  say "a root app's hash leaves out the docs and the other apps"
  local repo before path
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/src" "$repo/.claude" "$repo/web"
  printf 'web\n' >"$repo/.apps"
  before="$(hash_of "$repo")"
  for path in README.md CLAUDE.md .claude/guide.md web/one; do
    printf 'one\n' >"$repo/$path"
    assert_eq "$(hash_of "$repo")" "$before" "a root app's hash after a new $path"
  done
  git -C "$repo" add web/one
  printf 'two\n' >"$repo/web/one"
  assert_eq "$(hash_of "$repo")" "$before" "a root app's hash after an edit to another app's staged file"
  printf 'one\n' >"$repo/src/one"
  [ "$(hash_of "$repo")" != "$before" ] || die "a root app's hash missed its own src/one"
}

test_hash_places() {
  say "an app's hash is the same in every worktree of its repo, and differs by toolchain"
  local repo tree before
  repo="$(new_repo)"
  keep "$repo"
  mkdir "$repo/one"
  printf 'one\n' >"$repo/one/file"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m apps
  tree="$repo/.worktrees/one"
  git -C "$repo" worktree add -q "$tree"
  before="$(hash_of "$repo/one")"
  assert_eq "$(hash_of "$tree/one")" "$before" "an app's hash in a worktree"
  [ "$(TOOLCHAIN_VERSION=two hash_of "$repo/one")" != "$before" ] || die "an app's hash missed its toolchain's version"
}

test_hash_links() {
  say "an app's hash changes with a file or a folder it holds a symlink to"
  local repo before
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/one" "$repo/shared/lib"
  printf 'one\n' | tee "$repo/shared/file" "$repo/shared/lib/file" >"$repo/shared/other"
  ln -s ../shared/file "$repo/one/file"
  ln -s ../shared/lib "$repo/one/lib"
  before="$(hash_of "$repo/one")"
  printf 'two\n' >"$repo/shared/other"
  assert_eq "$(hash_of "$repo/one")" "$before" "an app's hash after an edit to a file it has no symlink to"
  printf 'two\n' >"$repo/shared/file"
  [ "$(hash_of "$repo/one")" != "$before" ] || die "an app's hash missed an edit to a file it holds a symlink to"
  before="$(hash_of "$repo/one")"
  printf 'two\n' >"$repo/shared/lib/file"
  [ "$(hash_of "$repo/one")" != "$before" ] || die "an app's hash missed an edit in a folder it holds a symlink to"
}

test_gate_audit() {
  say "an app's ci fails on its packages' audit, even when none of its files changed"
  local repo app ran words
  gate_app
  expect_ok "$app/bin/ci"
  : >"$WORK/packages--audit"
  for words in ci "ci --changed"; do
    read -r -a words <<<"$words"
    expect_fail "$app/bin/${words[0]}" "${words[@]:1}"
    assert_eq "$(tail -n 2 "${LAST_LOG}")" "one finding
bin/ci: gate RED (main) — the packages did not pass their audit (above)." "what ${words[*]} said of an audit that failed"
    printf 'more\n' >>"$app/kept.txt"
  done
}

test_steps_stop() {
  say "Ctrl-C stops every step of an app's ci and leaves no temp file"
  local repo app ran step home="$WORK/stop/home"
  gate_app
  for step in format lint build test; do
    slow_to_stop "$app/bin/$step"
  done
  mkdir -p "$home"
  stopped_clean "an app's ci" INT "$home" 12 env TMPDIR="$home" "$app/bin/ci"
}

test_steps_at_once() {
  say "an app's ci runs its four steps at once"
  local repo app ran step
  gate_app
  export RUNNING="$WORK/steps-running"
  mkdir "$RUNNING"
  for step in format lint build test; do
    counting_tool "$app/bin/$step"
  done
  expect_ok "$app/bin/ci" --force
  assert_eq "$(most_at_once)" 4 "the most steps that ran at once"
  unset RUNNING
}

run_tests test_gate test_gate_changed test_gate_scripts test_gate_red test_edited_run test_root_hash test_hash_places test_hash_links test_gate_audit test_steps_stop test_steps_at_once
