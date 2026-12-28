#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
# shellcheck source=../../lib/knobs.sh
. "$HERE/lib/knobs.sh"
load twins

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
  local repo id name stub="$WORK/eight-cpus" none="$WORK/no-id" bare=(env)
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
  printf '%s\n' "elsewhere files=99 steps=1" "$id files=7 tests=3" >"$repo/.ci-knobs"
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
  say "a knob set in the environment wins over the core count"
  local stub="$WORK/cpus" probe="$WORK/probe"
  knob_probe "$probe"
  fake_cpus "$stub" 8
  assert_eq "$(on_cpus "$stub" BIN_KNOB_APPS=7 BIN_KNOB_FILES=3 BIN_KNOB_BATCHES=8 BIN_KNOB_STEPS=1 BIN_KNOB_TESTS=2 \
    BIN_KNOB_TOOLS=1 "$probe" apps files batches steps tests tools | tr '\n' ' ')" \
    "apps=7 files=3 batches=8 steps=1 tests=2 tools=1 " "the settings taken from the environment"
  assert_eq "$(on_cpus "$stub" BIN_KNOB_TESTS=0 BIN_KNOB_TOOLS=0 "$probe" tests tools | tr '\n' ' ')" "tests=0 tools=0 " \
    "the two knobs that take 0 for no limit"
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
  unset RUNNING
}

run_tests test_knob_formulas test_knob_set test_knob_saved test_knob_tests test_pool test_forgotten_job
