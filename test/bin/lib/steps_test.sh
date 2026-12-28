#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load knobs language_cases stopping

test_steps() {
  say "bin/ci runs an app's four steps at once"
  local repo lang app serial="" stubs="$WORK/steps-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
  saying "$stubs/cargo" "echo '{ \"target_directory\": \"$repo/rust/target\" }'"
  export RUNNING="$WORK/steps-running"
  for lang in typescript svelte javascript python rails rust ios shell; do
    counting_steps "$repo" "$lang"
    app="$(cd "$repo/$lang" && pwd)"
    expect_ok untuned PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
    [ "$(most_at_once)" -ge 2 ] || serial+=" $lang"
  done
  unset RUNNING
  [ -z "$serial" ] || die "bin/ci ran its steps one at a time:$serial"
}

test_steps_no_record() {
  say "steps_init --no-record never skips a recorded step and writes no step record"
  local repo log="$WORK/steps.log" ran="$WORK/steps.ran"
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/.git/ci-passes"
  : >"$repo/.git/ci-passes/format-hash1"
  cd "$repo" || return
  # shellcheck source=../../bin/lib/passes.sh
  . "$BIN_STUBS/bin/lib/passes.sh"
  # shellcheck source=../../bin/lib/steps.sh
  . "$BIN_STUBS/bin/lib/steps.sh"
  : >"$log"
  eval 'tree_hash() { echo hash1; }'
  steps_init 0 "hash1" "$log" main '' --no-record
  start_step format bash -c "echo ran >'$ran'"
  start_step lint true
  finish_steps >"$WORK/steps.out"
  [ -f "$ran" ] || die "steps --no-record skipped a step whose sentinel held the hash"
  grep -q "unchanged since it passed" "$WORK/steps.out" && die "steps --no-record reported a skip"
  assert_eq "$(passes_of "$repo")" "./format-hash1" "the sentinels after steps --no-record"
  steps_init 0 "hash1" "$log" main ''
  start_step format bash -c "echo again >'$ran'"
  start_step lint true
  finish_steps >"$WORK/steps.out"
  assert_eq "$(cat "$ran")" "ran" "a step whose sentinel is in the store"
  grep -qF "[1/2] format ✓ (unchanged since it passed)" "$WORK/steps.out" || die "steps did not report the step it skipped"
  assert_eq "$(passes_of "$repo")" "$(printf '%s\n' ./format-hash1 ./lint-hash1)" "the sentinels after a recorded run"
}

test_edited_run() {
  say "a file edited while the steps run saves no pass, and a run nothing edits saves all four"
  local repo lang name app edited saved stubs="$WORK/edit-stubs" edit="$WORK/edit"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$stubs" "$repo/tests"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
  for lang in typescript shell; do
    mkdir -p "$repo/$lang/node_modules/.bin"
    cp "$stubs/npm" "$repo/$lang/node_modules/.bin/tsc"
    app="$(cd "$repo/$lang" && pwd)"
    for name in format lint build; do
      printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_$lang/$name"
    done
    printf '%s\n' '#!/usr/bin/env bash' "[ ! -f '$edit' ] || echo good >\"\$(cat '$edit')\"" >"$repo/bin/_$lang/test"
    for edited in "$app/app.txt" "$repo/bin/_$lang/added"; do
      echo bad >"$edited"
      printf '%s' "$edited" >"$edit"
      saved="$(passes_of "$repo")"
      expect_ok env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      grep -q "no sentinel: " "${LAST_LOG}" || die "$lang ci did not say it saved nothing"
      assert_eq "$(passes_of "$repo")" "$saved" "the passes $lang ci saved after an edit to $edited during its run"
      rm "$edit"
      echo bad >"$edited"
      expect_ok env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci skipped a tree no step had passed"
      grep -qF "(unchanged since it passed)" "${LAST_LOG}" && die "$lang ci held a pass for a tree no step had passed"
      grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci saved nothing for a run nothing edited"
      saved="$(passes_of "$repo")"
      run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      assert_eq "$LAST_RC $(cat "${LAST_LOG}")" "0 " "a second $lang ci with nothing edited"
      assert_eq "$(passes_of "$repo")" "$saved" "the passes after a second $lang ci"
    done
  done
  printf '%s\n' '#!/usr/bin/env bash' "[ ! -f '$edit' ] || echo good >'$repo/notes.txt'" >"$repo/tests/run"
  chmod +x "$repo/tests/run"
  echo bad >"$repo/notes.txt"
  : >"$edit"
  saved="$(passes_of "$repo")"
  expect_ok "$repo/bin/_root-tests"
  grep -q "root-suite: no sentinel: " "${LAST_LOG}" || die "the suite did not say it saved nothing"
  assert_eq "$(passes_of "$repo")" "$saved" "the passes the suite saved after an edit during its run"
  rm "$edit"
  expect_ok "$repo/bin/_root-tests"
  grep -q '^\./suite-' <<<"$(passes_of "$repo")" || die "the suite saved nothing for a run nothing edited"
}

killed_step() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
. "${BASH_SOURCE[0]%/*}/../lib/tmp.sh"
tmp_file held >/dev/null
tmp_dir held >/dev/null
: >"$TMPDIR/a-tool-left-this"
kill -KILL "$$"
EOF
  chmod +x "$1"
}

test_steps_stop() {
  say "a language's bin/ci cut short, or with a step killed, leaves no process and no temp file"
  local repo lang name app home stubs="$WORK/stop-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
  saying "$stubs/cargo" "echo '{ \"target_directory\": \"$repo/rust/target\" }'"
  home="$(tmp_home "$repo")"
  for lang in typescript svelte javascript python rails rust ios shell; do
    mkdir -p "$repo/$lang"
    printf '%s\n' "$lang" >"$repo/$lang/app.txt"
    for name in format lint build test; do
      slow_to_stop "$repo/bin/_$lang/$name"
    done
    app="$(cd "$repo/$lang" && pwd)"
    stopped_clean "$lang ci" INT "$home" 12 env BIN_KNOB_STEPS=4 PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
    for name in format lint test; do
      printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_$lang/$name"
    done
    killed_step "$repo/bin/_$lang/build"
    run_log alone env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
    [ "$LAST_RC" -ne 0 ] || die "$lang ci passed with its build step killed"
    grep -qF "step 'build' failed" "${LAST_LOG}" || die "$lang ci did not report its killed build step"
    [ ! -e "${home%/*}" ] || die "$lang ci left a killed step's temp files: $(left_in "${home%/*}")"
  done
}

counting_steps() {
  local name
  mkdir -p "$1/$2" "$RUNNING"
  printf '%s\n' "$2" >"$1/$2/app.txt"
  for name in format lint build test; do
    cat >"$1/bin/_$2/$name" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
touch "$RUNNING/$$"
sleep 1
find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
rm "$RUNNING/$$"
EOF
  done
  rm -f "$RUNNING.counts"
}

test_knob_steps() {
  say "bin/ci takes steps at once from its knob"
  local repo app limit name
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  export RUNNING="$WORK/steps-running"
  counting_steps "$repo" shell
  app="$(cd "$repo/shell" && pwd)"
  for limit in 1 2; do
    rm -f "$RUNNING.counts"
    expect_ok env BIN_KNOB_STEPS="$limit" APP_DIR="$app" "$repo/bin/_shell/ci" --force
    assert_eq "$(most_at_once)" "$limit" "the most steps ran at once with the knob at $limit"
    assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 4 "the steps that ran with the knob at $limit"
  done
  unset RUNNING
  for name in format lint build test; do
    slow_to_stop "$repo/bin/_shell/$name"
  done
  stopped_clean "bin/ci with its steps knob at 1" INT "$(tmp_home "$repo")" 3 \
    env BIN_KNOB_STEPS=1 APP_DIR="$app" "$repo/bin/_shell/ci" --force
}

run_tests test_steps test_steps_no_record test_edited_run test_steps_stop test_knob_steps
