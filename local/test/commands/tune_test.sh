#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

tune_gate() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
passes="$(git rev-parse --path-format=absolute --git-common-dir)/ci-passes"
state=clean
[ -z "$(find "$passes" -type f 2>/dev/null)" ] || state=held
[ ! -e .ci-timeout ] || state=timed
[ ! -e .ci-knobs ] || state=tuned
[ -f loose.txt ] || state=bare
mkdir -p "$passes"
: >"$passes/build-abc"
printf '0123456789ab5\n' >.ci-timeout
a="${BIN_KNOB_APPS:--}" f="${BIN_KNOB_FILES:--}"
printf '%s %s %s %s %s\n' "$state" "$PWD" "${1:-full}" "$a" "$f" >>"$TUNE_LOG"
[ "${1:-}" != --build ] || exit 0
if [ "$a $f" = "${TUNE_RED:-}" ]; then
  echo "this setting breaks a test"
  exit 1
fi
awk -v want="$a/$f" 'BEGIN { RS = " " } { split($1, run, "=") } run[1] == want { print run[2] }' <<<"$TUNE_TIMES" >>"$CLOCK"
EOF
}

tune_repo() {
  local app
  repo="$(new_repo)"
  tune_gate "$repo/bin/ci"
  for app in "$@"; do
    printf '%s\n' "${app%%:*}" >>"$repo/.apps"
    saying "$repo/${app%%:*}/bin/test" "echo \"\${${app#*:}:-}\""
  done
  save "$repo" fixture
  printf 'loose\n' >"$repo/loose.txt"
}

tune_run() {
  local cores="$1"
  shift
  answering "$WORK/tools" getconf _NPROCESSORS_ONLN "echo $cores"
  answering "$WORK/tools" date +%s "awk '{ s += \$1 } END { print 1000 + s }' \"\$CLOCK\""
  : >"$WORK/clock"
  : >"$WORK/tune.log"
  run_log at "$repo" env PATH="$WORK/tools:$PATH" CLOCK="$WORK/clock" TUNE_LOG="$WORK/tune.log" "$@" tune
}

tune_kept() {
  KEPT="$(awk -F ' is kept in | and ends:' '/; its output is kept in / { print $2 }' "$LAST_LOG")"
  [ -f "$KEPT" ] || die "tune named a kept output that is not there: $KEPT"
  litter "${KEPT%/main/kept/*}"
}

test_tune() {
  say "tune builds once, times bin/ci at four settings in a copy and saves this computer's fastest"
  local repo
  tune_repo tools:BIN_KNOB_FILES api:NO_KNOB web:NO_KNOB
  printf '0123456789ab9\n' >"$repo/.ci-timeout"
  printf '%s\n' "elsewhere files=9" "this-computer files=1" >"$repo/.ci-knobs"
  git -C "$repo" add .ci-timeout .ci-knobs
  git -C "$repo" commit -q -m times
  mkdir -p "$repo/.git/ci-passes"
  : >"$repo/.git/ci-passes/held-pass"
  tune_run 4 TUNE_TIMES="2/4=100 1/4=89 3/4=80 2/2=85"
  assert_rc 0 "tune on three apps and four cores"
  assert_eq "$(cat "$LAST_LOG")" "tune: building every app once, so no run is timed from a cold start
tune: run 1 of 4: apps=2 files=4
tune: run 1 took 100s
tune: run 2 of 4: apps=1 files=4
tune: run 2 took 89s
tune: run 3 of 4: apps=3 files=4
tune: run 3 took 80s
tune: run 4 of 4: apps=2 files=2
tune: run 4 took 85s
tune: saved in .ci-knobs: this-computer apps=3 files=4" "what tune said"
  assert_eq "$(cat "$repo/.ci-knobs")" $'elsewhere files=9\nthis-computer apps=3 files=4' "the saved settings"
  assert_eq "$(cut -d ' ' -f 1,3- "$WORK/tune.log")" "clean --build - -
clean full 2 4
clean full 1 4
clean full 3 4
clean full 2 2" "the runs of bin/ci and the state each started in"
  ! grep -qF " $repo " "$WORK/tune.log" || die "tune ran bin/ci in the repo, not in a copy"
  assert_eq "$(git -C "$repo" status --porcelain | sort | tr '\n' ' ')" " M .ci-knobs ?? loose.txt " "what tune changed in the repo"
  assert_eq "$(ls "$repo/.git/ci-passes")" "held-pass" "the repo's saved passes after tune"
}

test_fewer_runs() {
  say "tune tries only what the repo reads, and keeps run 1 unless another is over 10% faster and passes"
  local repo
  tune_repo svc:BIN_KNOB_FILES
  tune_run 4 TUNE_TIMES="-/4=100 -/2=90"
  assert_rc 0 "tune on one app"
  assert_eq "$(cat "$repo/.ci-knobs")" "this-computer files=4" "the setting saved when another is 10% faster"
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 3 "the runs of bin/ci on one app"
  tune_run 4 TUNE_TIMES="-/4=100 -/2=50" TUNE_RED="- 2"
  assert_rc 0 "tune when a faster setting breaks a test"
  assert_eq "$(cat "$repo/.ci-knobs")" "this-computer files=4" "the setting saved when a faster one breaks a test"
  tune_kept
  grep -qxF "this setting breaks a test" "$KEPT" || die "tune kept a failed run's output without what bin/ci printed"
  tune_repo web:NO_KNOB api:NO_KNOB
  tune_run 4 TUNE_TIMES="2/-=100 1/-=100"
  assert_rc 0 "tune on two apps with no script tests"
  assert_eq "$(cat "$repo/.ci-knobs")" "this-computer apps=2" "the saved setting of two apps with no script tests"
  tune_repo web:NO_KNOB
  tune_run 4
  assert_rc 0 "tune on one app with no script tests"
  assert_eq "$(cat "$LAST_LOG")" "tune: this repo has one app and no script tests, so it has no setting to tune" "what tune said of it"
}

test_refuses() {
  say "tune saves nothing when it cannot time or cannot save"
  local repo
  tune_repo svc:BIN_KNOB_FILES
  run_log at "$repo" tune --fast
  assert_rc 2 "tune with an argument"
  assert_eq "$(cat "$LAST_LOG")" "tune: takes no arguments" "what tune said of an argument"
  tune_run 2 TUNE_RED="- 2"
  assert_rc 1 "tune on a repo whose bin/ci fails"
  grep -qxF "tune: bin/ci fails here as it stands, so there is nothing to time; fix it first" "$LAST_LOG" ||
    die "tune did not say bin/ci fails"
  tune_kept
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 2 "the runs of a failing bin/ci"
  saying "$repo/bin/_ci-timeout" 'exit 0'
  tune_run 2
  assert_rc 1 "tune on a computer with no id"
  assert_eq "$(cat "$LAST_LOG")" "tune: this computer has no id, so its settings cannot be saved" "what tune said of no id"
  [ ! -e "$repo/.ci-knobs" ] || die "tune saved a setting it should not have"
}

test_stopped() {
  say "tune stops the bin/ci it started when it is stopped"
  local repo
  tune_repo svc:BIN_KNOB_FILES
  slow_to_stop "$repo/bin/ci"
  command_stopped tune "$repo" 3
}

run_tests test_tune test_fewer_runs test_refuses test_stopped
