#!/usr/bin/env bash

KNOBS=(BIN_KNOB_APPS BIN_KNOB_FILES BIN_KNOB_STEPS BIN_KNOB_BATCHES BIN_KNOB_TESTS BIN_KNOB_TOOLS)

untuned() {
  local name drop=()
  for name in "${KNOBS[@]}"; do
    drop+=(-u "$name")
  done
  env "${drop[@]}" BIN_KNOBS_READ=1 "$@"
}

saved_probe() {
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$1/bin/lib/cpus.sh\"" >"$1/probe"
  cat >>"$1/probe" <<'EOF'
for name in apps files steps batches tests tools; do
  knob "$name"
  printf '%s=%s ' "$name" "$KNOB"
done
printf 'child=%s\n' "$(printenv BIN_KNOB_FILES || true)"
EOF
  chmod +x "$1/probe"
}

test_knob_saved() {
  say "a setting saved for this computer wins over the formula, and the environment wins over both"
  local repo id name line stub="$WORK/eight-cpus" none="$WORK/no-id" bare=(env)
  local formulas="apps=4 files=8 steps=4 batches=8 tests=0 tools=0 child="
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  saved_probe "$repo"
  fake_cpus "$stub" 8
  id="$("$repo/bin/_ci-timeout" --machine)"
  [ -n "$id" ] || die "this machine gave bin/_ci-timeout no id"
  for name in "${KNOBS[@]}" BIN_KNOBS_READ; do
    bare+=(-u "$name")
  done
  bare+=(PATH="$stub:$PATH")
  expect_ok "${bare[@]}" "$repo/probe"
  assert_eq "$(cat "${LAST_LOG}")" "$formulas" "the settings with no saved file"
  printf '%s\n' "elsewhere files=99 steps=1 nonsense" "$id files=07 tests=3" >"$repo/.ci-knobs"
  expect_ok "${bare[@]}" "$repo/probe"
  assert_eq "$(cat "${LAST_LOG}")" "apps=4 files=7 steps=4 batches=8 tests=3 tools=0 child=7" "the settings with a line saved for this computer"
  expect_ok "${bare[@]}" BIN_KNOB_FILES=5 "$repo/probe"
  assert_eq "$(cat "${LAST_LOG}")" "apps=4 files=5 steps=4 batches=8 tests=3 tools=0 child=5" "a saved line with files set in the environment"
  expect_ok "${bare[@]}" BIN_KNOBS_READ=1 "$repo/probe"
  assert_eq "$(cat "${LAST_LOG}")" "$formulas" "a saved line a parent script has already read"
  mkdir -p "$none"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$none/ioreg"
  chmod +x "$none/ioreg"
  expect_ok "${bare[@]}" PATH="$none:$stub:$PATH" "$repo/probe"
  assert_eq "$(cat "${LAST_LOG}")" "$formulas" "a saved line on a computer with no id"
  printf '%s\n' "elsewhere files=abc" >"$repo/.ci-knobs"
  expect_ok "${bare[@]}" "$repo/probe"
  assert_eq "$(cat "${LAST_LOG}")" "$formulas" "a broken line saved for another computer"
  for line in "files=abc" "bogus=3" "files" "apps=0" "tests=-1" "files=2 =3"; do
    printf '%s %s\n' "$id" "$line" >"$repo/.ci-knobs"
    run_log "${bare[@]}" "$repo/probe"
    assert_rc 2 "a line saved for this computer reading '$line'"
    grep -qF "bin/lib/cpus.sh: .ci-knobs: " "${LAST_LOG}" || die "a saved line reading '$line' was refused without naming the file"
    grep -qF "this computer's line ($id)" "${LAST_LOG}" || die "a saved line reading '$line' was refused without naming the line"
  done
  printf '%s files=abc\n' "$id" >"$repo/.ci-knobs"
  run_log "${bare[@]}" "$repo/probe"
  grep -qxF "bin/lib/cpus.sh: .ci-knobs: the files setting on this computer's line ($id) must be a whole number of at least 1, got 'abc'" \
    "${LAST_LOG}" || die "a saved setting that is not a number was not named: $(cat "${LAST_LOG}")"
  printf '%s bogus=3\n' "$id" >"$repo/.ci-knobs"
  run_log "${bare[@]}" "$repo/probe"
  grep -qxF "bin/lib/cpus.sh: .ci-knobs: 'bogus=3' on this computer's line ($id) is not a setting; write apps, files, steps, batches, tests or tools, as in files=8" \
    "${LAST_LOG}" || die "a saved word that is not a setting was not named: $(cat "${LAST_LOG}")"
  printf '%s files=2\n%s files=3\n' "$id" "$id" >"$repo/.ci-knobs"
  run_log "${bare[@]}" "$repo/probe"
  assert_rc 2 "two lines saved for this computer"
  grep -qxF "bin/lib/cpus.sh: .ci-knobs has more than one line for this computer ($id); keep one" "${LAST_LOG}" ||
    die "two lines saved for this computer were not named: $(cat "${LAST_LOG}")"
}

on_cpus() {
  local stub="$1"
  shift
  untuned PATH="$stub:$PATH" "$@"
}

knob_probe() {
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$BIN_STUBS/bin/lib/cpus.sh\"" \
    "for name in \"\$@\"; do" "  knob \"\$name\"" "  printf '%s=%s\n' \"\$name\" \"\$KNOB\"" 'done' >"$1"
  chmod +x "$1"
}

test_knob_formulas() {
  say "bin/lib/cpus.sh sets every knob from the core count"
  local stub probe="$WORK/probe" cores want
  knob_probe "$probe"
  while read -r cores want; do
    stub="$WORK/cpus-$cores"
    fake_cpus "$stub" "$cores"
    assert_eq "$(on_cpus "$stub" "$probe" apps files batches steps tests tools | tr '\n' ' ')" "$want " \
      "the settings on $cores core(s)"
  done <<'EOF'
1 apps=1 files=1 batches=1 steps=4 tests=0 tools=0
2 apps=1 files=2 batches=2 steps=4 tests=0 tools=0
3 apps=1 files=3 batches=3 steps=4 tests=0 tools=0
8 apps=4 files=8 batches=8 steps=4 tests=0 tools=0
18 apps=4 files=18 batches=18 steps=4 tests=0 tools=0
EOF
}

test_knob_set() {
  say "a knob set in the environment wins over the core count, and a bad setting fails loudly"
  local stub="$WORK/cpus" probe="$WORK/probe" name bad
  knob_probe "$probe"
  fake_cpus "$stub" 8
  assert_eq "$(on_cpus "$stub" BIN_KNOB_APPS=7 BIN_KNOB_FILES=3 BIN_KNOB_BATCHES=08 BIN_KNOB_STEPS=1 BIN_KNOB_TESTS=2 \
    BIN_KNOB_TOOLS=1 "$probe" apps files batches steps tests tools | tr '\n' ' ')" \
    "apps=7 files=3 batches=8 steps=1 tests=2 tools=1 " "the settings taken from the environment"
  assert_eq "$(on_cpus "$stub" BIN_KNOB_TESTS=0 BIN_KNOB_TOOLS=0 "$probe" tests tools | tr '\n' ' ')" "tests=0 tools=0 " \
    "the two knobs that take 0 for no limit"
  for bad in 0 -1 x 1.5 "2 3"; do
    for name in apps files steps batches; do
      run_log on_cpus "$stub" "BIN_KNOB_$(printf '%s' "$name" | tr '[:lower:]' '[:upper:]')=$bad" "$probe" "$name"
      assert_rc 2 "the $name knob set to '$bad'"
      grep -qxF "bin/lib/cpus.sh: the $name setting must be a whole number of at least 1, got '$bad'" "${LAST_LOG}" ||
        die "the $name knob set to '$bad' did not say why: $(cat "${LAST_LOG}")"
    done
  done
  for name in tests tools; do
    run_log on_cpus "$stub" "BIN_KNOB_$(printf '%s' "$name" | tr '[:lower:]' '[:upper:]')=-1" "$probe" "$name"
    assert_rc 2 "the $name knob set to '-1'"
    grep -qxF "bin/lib/cpus.sh: the $name setting must be a whole number of at least 0, got '-1'" "${LAST_LOG}" ||
      die "the $name knob set to '-1' did not say why: $(cat "${LAST_LOG}")"
  done
  run_log on_cpus "$stub" "$probe" speed
  assert_rc 2 "a knob that does not exist"
  grep -qxF "bin/lib/cpus.sh: no setting named 'speed'" "${LAST_LOG}" || die "an unknown knob did not say why"
}

jobs_repo() {
  local name
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  for name in a b c d e; do
    mkdir -p "$repo/$name/test"
    printf '%s\n' '#!/usr/bin/env bash' >"$repo/$name/test/run"
    chmod +x "$repo/$name/test/run"
  done
  cat >"$repo/bin/_shell/build" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
touch "$RUNNING/$$"
if [ "${APP_DIR##*/}" = a ]; then
  for _ in $(seq 1 100); do
    [ "$(find "$RUNNING" -type f | wc -l)" -lt 2 ] || break
    sleep 0.1
  done
fi
find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
printf '%s\n' "$*" >>"$RUNNING.args"
sleep 0.3
rm "$RUNNING/$$"
EOF
  export RUNNING="$WORK/running"
  mkdir -p "$RUNNING"
}

most_at_once() {
  sort -n "$RUNNING.counts" | tail -n 1 | tr -d ' '
}

test_knob_apps() {
  say "the dispatcher takes apps at once from its knob, and --jobs wins over the knob"
  local repo id
  jobs_repo
  expect_ok env BIN_KNOB_APPS=2 "$repo/bin/build"
  assert_eq "$(most_at_once)" 2 "the most apps ran at once with the knob at 2"
  : >"$RUNNING.counts"
  expect_ok env BIN_KNOB_APPS=5 "$repo/bin/build" --jobs 2
  assert_eq "$(most_at_once)" 2 "the most apps ran at once with --jobs 2 and the knob at 5"
  run_log env BIN_KNOB_APPS=0 "$repo/bin/build"
  assert_rc 2 "the dispatcher with its apps knob at 0"
  grep -qxF "bin/lib/cpus.sh: the apps setting must be a whole number of at least 1, got '0'" "${LAST_LOG}" ||
    die "the dispatcher did not say why it refused its apps knob"
  id="$("$repo/bin/_ci-timeout" --machine)"
  [ -n "$id" ] || die "this machine gave bin/_ci-timeout no id"
  printf '%s apps=3\n' "$id" >"$repo/.ci-knobs"
  : >"$RUNNING.counts"
  expect_ok env -u BIN_KNOB_APPS -u BIN_KNOBS_READ "$repo/bin/build"
  assert_eq "$(most_at_once)" 3 "the most apps ran at once with 3 saved for this computer"
  unset RUNNING
}

meeting_twins() {
  local name
  for name in aa zz; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$app/$name"
    chmod +x "$app/$name"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "for _ in \$(seq 1 100); do" \
    "  [ ! -e \"$1\" ] || exit 0" '  sleep 0.1' 'done' 'exit 1' >"$app/test/aa_test.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ": >\"$1\"" >"$app/test/zz_test.sh"
  chmod +x "$app/test/aa_test.sh" "$app/test/zz_test.sh"
}

test_knob_files() {
  say "shell bin/test takes test files at once from its knob"
  local lang=shell repo app stub="$WORK/one-cpu"
  fresh_app
  fake_cpus "$stub" 1
  meeting_twins "$WORK/last-started"
  expect_ok on_cpus "$stub" BIN_KNOB_FILES=2 APP_DIR="$app" "$repo/bin/_shell/test" --all
  run_log on_cpus "$stub" BIN_KNOB_FILES=none APP_DIR="$app" "$repo/bin/_shell/test" --all
  assert_rc 2 "shell bin/test with its files knob set to a word"
  grep -qxF "bin/lib/cpus.sh: the files setting must be a whole number of at least 1, got 'none'" "${LAST_LOG}" ||
    die "shell bin/test did not say why it refused its files knob"
}

knob_refused() {
  local lang="$1" script="$2" repo app
  say "$lang bin/$script refuses a batches knob that is not a whole number"
  shift 2
  committed_app
  BIN_KNOB_BATCHES=none run_log leaf "$app" "$lang" "$script" "$@"
  assert_rc 2 "$lang bin/$script with its batches knob set to a word"
  grep -qxF "bin/lib/cpus.sh: the batches setting must be a whole number of at least 1, got 'none'" "${LAST_LOG}" ||
    die "$lang bin/$script did not say why it refused its batches knob: $(cat "${LAST_LOG}")"
}

test_shell_build_batches() { knob_refused shell build; }

test_javascript_build_batches() { knob_refused javascript build --all; }

within() {
  local seconds="$1"
  shift
  perl -e 'my $limit = shift;
    my $pid = fork;
    die "fork: $!\n" unless defined $pid;
    if (!$pid) { setpgrp(0, 0); exec @ARGV; exit 127 }
    $SIG{ALRM} = sub { kill "KILL", -$pid; exit 142 };
    alarm $limit;
    waitpid $pid, 0;
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$seconds" "$@"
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
  run_log env BIN_KNOB_STEPS=0 APP_DIR="$app" "$repo/bin/_shell/ci" --force
  assert_rc 2 "bin/ci with its steps knob at 0"
  grep -qxF "bin/lib/cpus.sh: the steps setting must be a whole number of at least 1, got '0'" "${LAST_LOG}" ||
    die "bin/ci did not say why it refused its steps knob: $(cat "${LAST_LOG}")"
  unset RUNNING
  for name in format lint build test; do
    slow_to_stop "$repo/bin/_shell/$name"
  done
  stopped_clean "bin/ci with its steps knob at 1" INT "$(tmp_home "$repo")" 3 \
    env BIN_KNOB_STEPS=1 APP_DIR="$app" "$repo/bin/_shell/ci" --force
}

counting_tool() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
touch "$RUNNING/$$"
sleep 0.5
find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
rm "$RUNNING/$$"
EOF
  chmod +x "$1"
}

plain_leaf() {
  local app="$1" lang="$2" script="$3"
  shift 3
  (cd "$app" && untuned APP_DIR="$app" "$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/$script" "$@")
}

test_rails_lint_tools() {
  say "rails bin/lint takes tools at once from its knob"
  local repo app stubs="$WORK/tool-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/rails" "$stubs"
  printf 'rails\n' >"$repo/rails/app.txt"
  app="$(cd "$repo/rails" && pwd)"
  counting_tool "$stubs/bundle"
  export RUNNING="$WORK/tools-running"
  mkdir "$RUNNING"
  expect_ok env PATH="$stubs:$PATH" BIN_KNOB_TOOLS=1 APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_rails/lint" --all
  assert_eq "$(most_at_once)" 1 "the most tools rails bin/lint ran at once with the knob at 1"
  assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 2 "the tools rails bin/lint ran with the knob at 1"
  rm "$RUNNING.counts"
  expect_ok untuned PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_rails/lint" --all
  assert_eq "$(most_at_once)" 2 "the most tools rails bin/lint ran at once with no knob set"
  run_log env PATH="$stubs:$PATH" BIN_KNOB_TOOLS=some APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_rails/lint" --all
  assert_rc 2 "rails bin/lint with its tools knob set to a word"
  unset RUNNING
}

test_typescript_build_tools() {
  say "typescript bin/build takes tools at once from its knob"
  local lang=typescript repo app tools
  committed_app
  tools="$app/node_modules/.bin"
  mv "$tools/tsc" "$tools/tsc.real"
  counting_tool "$tools/tsc"
  printf 'exec "%s" "$@"\n' "$tools/tsc.real" >>"$tools/tsc"
  export RUNNING="$WORK/tools-running"
  mkdir "$RUNNING"
  BIN_KNOB_TOOLS=1 expect_ok leaf "$app" "$lang" build
  assert_eq "$(most_at_once)" 1 "the most tools typescript bin/build ran at once with the knob at 1"
  assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 2 "the tools typescript bin/build ran with the knob at 1"
  rm "$RUNNING.counts"
  expect_ok plain_leaf "$app" "$lang" build
  assert_eq "$(most_at_once)" 2 "the most tools typescript bin/build ran at once with no knob set"
  BIN_KNOB_TOOLS=some run_log leaf "$app" "$lang" build
  assert_rc 2 "typescript bin/build with its tools knob set to a word"
  unset RUNNING
}

test_knob_tests() {
  say "a test file takes its tests at once from its knob"
  local script="$WORK/counted" limit
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/suite.sh\"" >"$script"
  cat >>"$script" <<'EOF'
counted() {
  touch "$RUNNING/$1"
  sleep 0.5
  find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
  rm "$RUNNING/$1"
}
test_one() { counted one; }
test_two() { counted two; }
test_three() { counted three; }
test_four() { counted four; }
run_tests test_one test_two test_three test_four
run_tests test_one test_two
EOF
  chmod +x "$script"
  export RUNNING="$WORK/tests-running"
  mkdir "$RUNNING"
  for limit in 1 2; do
    rm -f "$RUNNING.counts"
    expect_ok env BIN_KNOB_TESTS="$limit" "$script"
    assert_eq "$(most_at_once)" "$limit" "the most tests ran at once with the knob at $limit"
    assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 6 "the tests that ran with the knob at $limit"
  done
  rm -f "$RUNNING.counts"
  expect_ok untuned "$script"
  [ "$(most_at_once)" -ge 3 ] || die "with no knob set, a test file ran at most $(most_at_once) of its four tests at once"
  run_log env BIN_KNOB_TESTS=many "$script"
  assert_rc 2 "a test file with its tests knob set to a word"
  grep -qxF "bin/lib/cpus.sh: the tests setting must be a whole number of at least 0, got 'many'" "${LAST_LOG}" ||
    die "a test file did not say why it refused its tests knob: $(cat "${LAST_LOG}")"
  unset RUNNING
}

pool_probe() {
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$BIN_STUBS/bin/lib/cpus.sh\"" >"$1"
  cat >>"$1" <<'EOF'
job() {
  touch "$RUNNING/$1"
  sleep 0.3
  find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
  rm "$RUNNING/$1"
  [ "$1" != 3 ]
}
pool_open "$1" "$2"
[ "$POOL" -eq "$1" ]
if [ "$1" -eq 0 ]; then
  [ ! -e "$2" ]
  exit 0
fi
pids=()
for n in 1 2 3 4 5; do
  recorded "$2.$n" pooled job "$n" &
  pids+=("$!")
done
failed=0
for n in 1 2 3 4 5; do
  job_passed "$2.$n" "${pids[$((n - 1))]}" || failed=$((failed + 1))
done
exit "$failed"
EOF
  chmod +x "$1"
}

test_forgotten_job() {
  say "a job's result stands after bash forgets the job, as it does when a later process gets its id"
  local script="$WORK/forgets" log="$WORK/forgets.log" limit
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/suite.sh\"" \
    ". \"$BIN_STUBS/bin/lib/steps.sh\"" >"$script"
  cat >>"$script" <<'EOF'
cat() {
  command cat "$@"
  disown -a
}
test_slow() { sleep 0.5; }
test_quick() { echo quick-ran; }
test_red() { false; }
audit_ran() { return 3; }
run_all "$WORK/logs" run_test test_slow test_quick
if run_all "$WORK/logs" run_test test_slow test_red; then exit 9; fi
recorded "$WORK/audit.rc" audit_ran &
audit=$!
steps_init 1 "" "$WORK/steps" main "" --no-record
start_step format sleep 0.5
start_step lint true
finish_steps
rc=0
job_passed "$WORK/audit.rc" "$audit" || rc=$?
[ "$rc" -eq 3 ]
steps_init 1 "" "$WORK/steps" main "" --no-record
start_step format sleep 0.5
start_step lint false
if finish_steps; then exit 8; fi
rc=0
recorded "$WORK/killed.rc" sleep 1 &
kill "$!"
job_passed "$WORK/killed.rc" "$!" || rc=$?
[ "$rc" -eq 1 ]
echo end-reached
EOF
  chmod +x "$script"
  for limit in 0 2; do
    BIN_KNOB_STEPS="$((limit == 0 ? 4 : limit))" BIN_KNOB_TESTS="$limit" "$script" >"$log" 2>&1 ||
      die "a forgotten job lost its result with the tests knob at $limit: $(cat "$log")"
    grep -q quick-ran "$log" || die "a forgotten job's output was not shown"
    grep -qx end-reached "$log" || die "the script did not reach its end: $(cat "$log")"
    if grep -q "not a child" "$log"; then die "bash was asked for a job it forgot"; fi
  done
}

test_pool() {
  say "a pool runs no more jobs at once than its slots, and hands back each job's result"
  local probe="$WORK/probe"
  pool_probe "$probe"
  export RUNNING="$WORK/pool-running"
  mkdir "$RUNNING"
  run_log "$probe" 2 "$WORK/slots"
  assert_rc 1 "a pool of 2 running five jobs, one of which fails"
  assert_eq "$(most_at_once)" 2 "the most jobs a pool of 2 ran at once"
  assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 5 "the jobs a pool of 2 ran"
  expect_ok "$probe" 0 "$WORK/none"
  unset RUNNING
}
