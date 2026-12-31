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
a="${BIN_KNOB_APPS:--}" f="${BIN_KNOB_FILES:--}" s="${BIN_KNOB_STEPS:--}"
b="${BIN_KNOB_BATCHES:--}" o="${BIN_KNOB_TOOLS:--}"
printf '%s %s %s %s %s %s %s\n' "$state" "$PWD" "$a" "$f" "$s" "$b" "$o" >>"$TUNE_LOG"
if [ -n "${TUNE_RED:-}" ]; then
  echo "a test is red"
  exit 1
fi
if [ -n "${TUNE_LATE:-}" ] && [ "$(wc -l <"$TUNE_LOG")" -gt 1 ]; then
  echo "a test is red now"
  exit 1
fi
if [ "$f $s" = "2 4" ]; then
  echo "this setting breaks a test"
  exit 1
fi
if [ -n "${TUNE_FLAT:-}" ]; then
  echo 100 >>"$CLOCK"
  exit 0
fi
awk -v a="$a" -v f="$f" -v s="$s" -v b="$b" -v o="$o" '
  function gap(v, best) {
    if (v == "-") return 0
    return v - best < 0 ? best - v : v - best
  }
  BEGIN { print 100 + 7 * gap(a, 3) + 3 * gap(f, 6) + 5 * gap(s, 2) + 4 * gap(b, 2) + (o == "0" ? 9 : 0) }' >>"$CLOCK"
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
  local path
  KEPT=()
  while IFS= read -r path; do
    [ -f "$path" ] || die "tune named a kept output that is not there: $path"
    litter "${path%/main/kept/*}"
    KEPT+=("$path")
  done < <(awk -F ' is kept in | and ends:' '/; its output is kept in / { print $2 }' "$LAST_LOG")
}

test_tune() {
  say "tune times bin/ci at each setting in a copy and saves this computer's fastest"
  local repo
  tune_repo tools:BIN_KNOB_FILES api:BIN_KNOB_TOOLS web:BIN_KNOB_BATCHES
  printf '0123456789ab9\n' >"$repo/.ci-timeout"
  printf '%s\n' "elsewhere files=9" "this-computer files=1" >"$repo/.ci-knobs"
  git -C "$repo" add .ci-timeout .ci-knobs
  git -C "$repo" commit -q -m times
  mkdir -p "$repo/.git/ci-passes"
  : >"$repo/.git/ci-passes/held-pass"
  tune_run 4
  assert_rc 0 "tune on three apps and four cores"
  assert_eq "$(cat "$repo/.ci-knobs")" $'elsewhere files=9\nthis-computer apps=3 files=6 steps=2 batches=2 tools=1' "the saved settings"
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 52 "the runs of bin/ci"
  assert_eq "$(cut -d ' ' -f 1 "$WORK/tune.log" | sort -u)" "clean" "the state each run of bin/ci started in"
  ! grep -qF " $repo " "$WORK/tune.log" || die "tune ran bin/ci in the repo, not in a copy"
  grep -qE "^ +100 +3 +3 +6 +2 +2 +1  fastest, saved$" "$LAST_LOG" || die "tune did not list its fastest setting"
  grep -qE "^ +140 +3 +2 +4 +4 +4 +0  the formula$" "$LAST_LOG" || die "tune did not list the formula's setting"
  assert_eq "$(grep -cE "^ +failed +1 +[123] +2 +4 +4 +0$" "$LAST_LOG")" 3 "the failed settings tune listed"
  tune_kept
  assert_eq "${#KEPT[@]}" 3 "the failed runs whose output tune kept"
  grep -qxF "this setting breaks a test" "${KEPT[0]}" || die "tune kept a failed run's output without what bin/ci printed"
  assert_eq "$(git -C "$repo" status --porcelain | sort | tr '\n' ' ')" " M .ci-knobs ?? loose.txt " "what tune changed in the repo"
  assert_eq "$(ls "$repo/.git/ci-passes")" "held-pass" "the repo's saved passes after tune"
}

test_one_knob() {
  say "tune times only the settings this repo's apps read, and keeps the formula on a tie"
  local repo
  tune_repo svc:NO_KNOB
  tune_run 2
  assert_rc 0 "tune on one app"
  assert_eq "$(cat "$repo/.ci-knobs")" "this-computer steps=2" "the saved setting"
  assert_eq "$(cut -d ' ' -f 3- "$WORK/tune.log" | sort | uniq -c | tr -s ' ' | tr '\n' ';')" \
    " 3 - - 1 - -; 3 - - 2 - -; 4 - - 4 - -;" "the settings tune ran bin/ci with"
  tune_run 2 TUNE_FLAT=1
  assert_rc 0 "tune with every setting as fast as the next"
  assert_eq "$(cat "$repo/.ci-knobs")" "this-computer steps=4" "the saved setting on a tie"
}

test_refuses() {
  say "tune saves nothing when it cannot time or cannot save"
  local repo
  tune_repo svc:NO_KNOB
  run_log at "$repo" tune --fast
  assert_rc 2 "tune with an argument"
  assert_eq "$(cat "$LAST_LOG")" "tune: takes no arguments" "what tune said of an argument"
  tune_run 2 TUNE_RED=1
  assert_rc 1 "tune on a repo whose bin/ci fails"
  grep -qxF "tune: bin/ci fails here as it stands, so there is nothing to time; fix it first" "$LAST_LOG" ||
    die "tune did not say bin/ci fails"
  tune_kept
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 1 "the runs of a failing bin/ci"
  tune_run 2 TUNE_LATE=1
  assert_rc 1 "tune on a repo whose bin/ci passes once"
  grep -qxF "tune: no setting passed every run, so nothing was saved" "$LAST_LOG" || die "tune did not say no setting passed"
  tune_kept
  saying "$repo/bin/_ci-timeout" 'exit 0'
  tune_run 2
  assert_rc 1 "tune on a computer with no id"
  assert_eq "$(cat "$LAST_LOG")" "tune: this computer has no id, so its settings cannot be saved" "what tune said of no id"
  [ ! -e "$repo/.ci-knobs" ] || die "tune saved a setting it should not have"
}

test_stopped() {
  say "tune stops the bin/ci it started when it is stopped"
  local repo
  tune_repo svc:NO_KNOB
  slow_to_stop "$repo/bin/ci"
  command_stopped tune "$repo" 3
}

run_tests test_tune test_one_knob test_refuses test_stopped
