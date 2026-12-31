#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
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

test_gate_red() {
  say "an app's ci fails on a step that fails or warns, a missing package and a wrong toolchain"
  local repo app ran
  gate_app
  printf '%s\n' '#!/usr/bin/env bash' "toolchain_check() { [ ! -f \"$WORK/toolchain\" ]; }" \
    "packages_check() { [ ! -f \"$WORK/packages\" ]; }" >"$app/bin/lib/toolchain.sh"
  : >"$WORK/packages"
  expect_fail env CI="" "$app/bin/ci"
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: gate RED (main) — packages are not installed (above)." "what a ci with no packages said"
  : >"$WORK/toolchain"
  expect_fail env CI="" "$app/bin/ci"
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: gate RED (main) — the toolchain does not match its pin (above)." \
    "what a ci on another toolchain said"
  rm "$WORK/packages" "$WORK/toolchain"
  gate_script "$app/bin/lint" <<<$'echo "a finding"\nexit 1'
  gate_script "$app/bin/ci" <<'EOF'
. "$here/lib/gate.sh"
warned() { grep -q careful "$1"; }
run_ci "$@"
EOF
  gate_script "$app/bin/build" <<<'echo careful'
  expect_fail "$app/bin/ci"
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

hash_of() { helper_probe "$1" shell/bin/lib/gate.sh tree_hash; }

test_root_hash() {
  say "a root app's hash leaves out the docs and the other apps"
  local repo before path
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/src" "$repo/.claude"
  shell_app "$repo/web"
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

audits() {
  export AUDIT_TOOL="$1 audit" BRANCH=main
  start_audit
  wait
  hold_audit
}

audit_of() {
  export -f audits
  REAL_AUDIT=1 run_log helper_probe "$WORK/app" "$1/bin/lib/gate.sh" audits "$1"
}

test_audit() {
  say "uv audit and cargo audit pass a safe lockfile, name an unsafe package, and say when the network did not answer"
  local lang app="$WORK/app" stubs="$WORK/broken-audit"
  mkdir -p "$app"
  printf '%s\n' '[project]' 'name = "app"' 'version = "0.1.0"' 'requires-python = ">=3.12"' >"$app/pyproject.toml"
  printf '%s\n' 'version = 1' 'revision = 3' 'requires-python = ">=3.12"' '' '[[package]]' 'name = "app"' \
    'version = "0.1.0"' 'source = { virtual = "." }' >"$app/uv.lock"
  printf '%s\n' '[package]' 'name = "app"' 'version = "0.1.0"' >"$app/Cargo.toml"
  printf '%s\n' 'version = 4' '' '[[package]]' 'name = "app"' 'version = "0.1.0"' >"$app/Cargo.lock"
  for lang in python rust; do
    audit_of "$lang"
    assert_rc 0 "$lang's audit of a safe lockfile"
  done
  printf '%s\n' 'dependencies = [{ name = "requests" }]' '' '[[package]]' 'name = "requests"' 'version = "2.19.0"' \
    'source = { registry = "https://pypi.org/simple" }' >>"$app/uv.lock"
  printf '%s\n' 'dependencies = ["time"]' '' '[[package]]' 'name = "time"' 'version = "0.1.43"' \
    'source = "registry+https://github.com/rust-lang/crates.io-index"' >>"$app/Cargo.lock"
  for lang in python rust; do
    audit_of "$lang"
    assert_rc 1 "$lang's audit of an unsafe package"
    grep -qxF "bin/ci: gate RED (main) — $lang audit found an unsafe package (above)." "${LAST_LOG}" ||
      die "$lang's audit did not report an unsafe package"
    HTTPS_PROXY=http://127.0.0.1:9 audit_of "$lang"
    grep -qxF "bin/ci: gate RED (main) — the network did not answer $lang audit (above)." "${LAST_LOG}" ||
      die "$lang's audit did not say the network did not answer"
  done
  saying "$stubs/cargo" 'exit 1'
  PATH="$stubs:$PATH" audit_of rust
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: gate RED (main) — rust audit could not run (above)." "what an audit that breaks said"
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

test_knob_steps() {
  say "an app's ci takes steps at once from its knob"
  local repo app ran limit step
  gate_app
  export RUNNING="$WORK/steps-running"
  mkdir "$RUNNING"
  for step in format lint build test; do
    counting_tool "$app/bin/$step"
  done
  for limit in 1 2; do
    rm -f "$RUNNING.counts"
    expect_ok env BIN_KNOB_STEPS="$limit" "$app/bin/ci" --force
    assert_eq "$(most_at_once)" "$limit" "the most steps ran at once with the knob at $limit"
    assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 4 "the steps that ran with the knob at $limit"
  done
  unset RUNNING
}

run_tests test_gate test_gate_changed test_gate_red test_edited_run test_root_hash test_hash_places test_audit test_steps_stop test_knob_steps
