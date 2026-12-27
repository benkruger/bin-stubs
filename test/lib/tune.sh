#!/usr/bin/env bash

tune_clock() {
  local real
  real="$(command -v date)"
  mkdir -p "$1"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "if [ \"\${1:-}\" = +%s ]; then" \
    "  awk '{ s += \$1 } END { print 1000 + s }' \"\$CLOCK\"" '  exit 0' 'fi' "exec \"$real\" \"\$@\"" >"$1/date"
  chmod +x "$1/date"
}

tune_gate() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
passes="$(git rev-parse --path-format=absolute --git-common-dir)/ci-passes"
state=clean
[ -z "$(find "$passes" -type f 2>/dev/null)" ] || state=held
[ ! -e .ci-timeout ] || state=timed
[ -f loose.txt ] || state=bare
mkdir -p "$passes"
: >"$passes/build-abc"
printf 'x 1 5\n' >.ci-timeout
a="${BIN_KNOB_APPS:--}" f="${BIN_KNOB_FILES:--}" s="${BIN_KNOB_STEPS:--}"
b="${BIN_KNOB_BATCHES:--}" t="${BIN_KNOB_TESTS:--}" o="${BIN_KNOB_TOOLS:--}"
printf '%s %s %s %s %s %s %s %s %s\n' "$state" "${BIN_KNOBS_READ:-0}" "$PWD" "$a" "$f" "$s" "$b" "$t" "$o" >>"$TUNE_LOG"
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
awk -v a="$a" -v f="$f" -v s="$s" -v b="$b" -v t="$t" -v o="$o" -v run="$(wc -l <"$TUNE_LOG")" '
  function gap(v, best) {
    if (v == "-") return 0
    return v - best < 0 ? best - v : v - best
  }
  BEGIN {
    if (t == "0") t = 16
    print 100 + 7 * gap(a, 3) + 3 * gap(f, 6) + 5 * gap(s, 2) + 4 * gap(b, 2) + 2 * gap(t, 4) + (o == "0" ? 9 : 0) - (run == 56)
  }' >>"$CLOCK"
EOF
  chmod +x "$1"
}

tune_run() {
  local repo="$1" cores="$2"
  shift 2
  fake_cpus "$WORK/tune-cpus-$cores" "$cores"
  tune_clock "$WORK/tune-clock"
  : >"$WORK/clock"
  : >"$WORK/tune.log"
  run_log untuned PATH="$WORK/tune-clock:$WORK/tune-cpus-$cores:$PATH" CLOCK="$WORK/clock" TUNE_LOG="$WORK/tune.log" "$@" "$repo/bin/tune"
}

tune_kept() {
  local path
  KEPT=()
  while IFS= read -r path; do
    [ -f "$path" ] || die "bin/tune named a kept output that is not there: $path"
    litter "${path%/*}"
    KEPT+=("$path")
  done < <(awk -F ' is kept in | and ends:' '/; its output is kept in / { print $2 }' "${LAST_LOG}")
}

test_tune() {
  say "bin/tune times bin/ci at each setting in a copy and saves this computer's fastest"
  local repo id
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  tune_gate "$repo/bin/ci"
  id="$("$repo/bin/_ci-timeout" --machine)"
  [ -n "$id" ] || die "this machine gave bin/_ci-timeout no id"
  mkdir -p "$repo/tools/test" "$repo/api/config" "$repo/web/node_modules"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/tools/test/run"
  chmod +x "$repo/tools/test/run"
  printf '%s\n' 'tuned() {' '  knob tests' '}' >"$repo/tools/lib.sh"
  : >"$repo/api/Gemfile"
  : >"$repo/api/config/application.rb"
  printf '{}\n' | tee "$repo/web/package.json" >"$repo/web/tsconfig.json"
  printf 'host 1 9\n' >"$repo/.ci-timeout"
  printf '%s\n' "elsewhere files=9" "$id files=1" >"$repo/.ci-knobs"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m fixture
  printf 'loose\n' >"$repo/loose.txt"
  mkdir -p "$repo/.git/ci-passes"
  : >"$repo/.git/ci-passes/held-pass"
  tune_run "$repo" 4
  assert_rc 0 "bin/tune on three apps and four cores"
  assert_eq "$(cat "$repo/.ci-knobs")" "elsewhere files=9"$'\n'"$id apps=3 files=6 steps=2 batches=2 tests=4 tools=1" "the saved settings"
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 56 "the runs of bin/ci"
  assert_eq "$(cut -d ' ' -f 1,2 "$WORK/tune.log" | sort -u)" "clean 1" "the state each run of bin/ci started in"
  ! cut -d ' ' -f 3 "$WORK/tune.log" | grep -qxF "$repo" || die "bin/tune ran bin/ci in the repo, not in a copy"
  grep -qE "^ +100 +3 +3 +6 +2 +2 +4 +1  fastest, saved$" "${LAST_LOG}" || die "bin/tune did not list its fastest setting: $(cat "${LAST_LOG}")"
  grep -qE "^ +164 +3 +2 +4 +4 +4 +0 +0  the formula$" "${LAST_LOG}" || die "bin/tune did not list the formula's setting: $(cat "${LAST_LOG}")"
  assert_eq "$(grep -cE "^ +failed +1 +[123] +2 +4 +4 +0 +0$" "${LAST_LOG}")" 3 "the failed settings bin/tune listed"
  tune_kept
  assert_eq "${#KEPT[@]}" 3 "the failed runs whose output bin/tune kept"
  grep -qxF "this setting breaks a test" "${KEPT[0]}" || die "bin/tune kept a failed run's output without what bin/ci printed"
  grep -qxF "bin/tune: saved in .ci-knobs: $id apps=3 files=6 steps=2 batches=2 tests=4 tools=1" "${LAST_LOG}" ||
    die "bin/tune did not say what it saved"
  assert_eq "$(git -C "$repo" status --porcelain | sort | tr '\n' ' ')" " M .ci-knobs ?? loose.txt " "what bin/tune changed in the repo"
  assert_eq "$(ls "$repo/.git/ci-passes")" "held-pass" "the repo's saved passes after bin/tune"
  assert_eq "$(cat "$repo/.ci-timeout")" "host 1 9" "the repo's time file after bin/tune"
}

test_tune_one_knob() {
  say "bin/tune times only the settings this repo's apps read, and keeps the formula on a tie"
  local repo id
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  tune_gate "$repo/bin/ci"
  id="$("$repo/bin/_ci-timeout" --machine)"
  mkdir -p "$repo/svc"
  : >"$repo/svc/pyproject.toml"
  : >"$repo/loose.txt"
  mkdir "$repo/svc/.venv"
  printf '%s\n' '#!/usr/bin/env bash' "printf '%s %s\\n' \"\$PWD\" \"\$*\" >>\"\$DEPS_LOG\"" >"$repo/bin/_python/dependencies"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m fixture
  tune_run "$repo" 2 DEPS_LOG="$WORK/deps.log"
  assert_rc 0 "bin/tune on one python app"
  assert_eq "$(sed 's|.*/repo/|/repo/|' "$WORK/deps.log")" "/repo/svc --locked" "the installs bin/tune ran in its copy"
  rm -r "$repo/svc/.venv"
  assert_eq "$(cat "$repo/.ci-knobs")" "$id steps=2" "the saved setting"
  assert_eq "$(cut -d ' ' -f 4- "$WORK/tune.log" | sort | uniq -c | tr -s ' ' | tr '\n' ';')" \
    " 3 - - 1 - - -; 3 - - 2 - - -; 4 - - 4 - - -;" "the settings bin/tune ran bin/ci with"
  tune_run "$repo" 2 TUNE_FLAT=1
  assert_rc 0 "bin/tune with every setting as fast as the next"
  assert_eq "$(cat "$repo/.ci-knobs")" "$id steps=4" "the saved setting on a tie"
}

test_tune_refuses() {
  say "bin/tune saves nothing when it cannot time or cannot save"
  local repo none="$WORK/tune-no-id"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  tune_gate "$repo/bin/ci"
  mkdir -p "$repo/svc" "$none"
  : >"$repo/svc/pyproject.toml"
  : >"$repo/loose.txt"
  run_log "$repo/bin/tune" --fast
  assert_rc 2 "bin/tune with an argument"
  grep -qxF "bin/tune: takes no arguments" "${LAST_LOG}" || die "bin/tune did not refuse an argument by name"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m fixture
  tune_run "$repo" 2 TUNE_RED=1
  assert_rc 1 "bin/tune on a repo whose bin/ci fails"
  grep -qxF "bin/tune: bin/ci fails here as it stands, so there is nothing to time; fix it first" "${LAST_LOG}" ||
    die "bin/tune did not say bin/ci fails: $(cat "${LAST_LOG}")"
  grep -qF "a test is red" "${LAST_LOG}" || die "bin/tune did not show the failing run's output"
  tune_kept
  assert_eq "${#KEPT[@]}" 1 "the failing first run whose output bin/tune kept"
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 1 "the runs of a failing bin/ci"
  [ ! -e "$repo/.ci-knobs" ] || die "bin/tune saved settings for a repo whose bin/ci fails"
  tune_run "$repo" 2 TUNE_LATE=1
  assert_rc 1 "bin/tune on a repo whose bin/ci passes once"
  grep -qxF "bin/tune: no setting passed every run, so nothing was saved" "${LAST_LOG}" ||
    die "bin/tune did not say no setting passed: $(cat "${LAST_LOG}")"
  tune_kept
  [ ! -e "$repo/.ci-knobs" ] || die "bin/tune saved a setting that did not pass every run"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$none/ioreg"
  chmod +x "$none/ioreg"
  tune_run "$repo" 2 PATH="$none:$PATH"
  assert_rc 1 "bin/tune on a computer with no id"
  grep -qxF "bin/tune: this computer has no id, so its settings cannot be saved" "${LAST_LOG}" ||
    die "bin/tune did not say this computer has no id: $(cat "${LAST_LOG}")"
  [ ! -s "$WORK/tune.log" ] || die "bin/tune ran bin/ci on a computer with no id"
  mkdir "$repo/empty"
  mv "$repo/svc/pyproject.toml" "$repo/empty/kept"
  tune_run "$repo" 2
  assert_rc 1 "bin/tune on a repo with no app"
  grep -qxF "bin/tune: no app here for bin/ci to run" "${LAST_LOG}" || die "bin/tune did not say the repo has no app"
}

test_tune_real_gate() {
  say "bin/tune runs every step of the real bin/ci on every run"
  local repo id name
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  id="$("$repo/bin/_ci-timeout" --machine)"
  mkdir -p "$repo/app/test"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/app/test/run"
  chmod +x "$repo/app/test/run"
  for name in format lint build; do
    printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_shell/$name"
  done
  cat >"$repo/bin/_shell/test" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/../lib/cpus.sh"
knob files
knob batches
f="${BIN_KNOB_FILES:--}" s="${BIN_KNOB_STEPS:--}"
printf '%s %s %s\n' "$f" "$s" "${BIN_KNOB_BATCHES:--}" >>"$TUNE_LOG"
echo "$((50 + 10 * (8 - f) + 4 * (s - 1)))" >>"$CLOCK"
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m fixture
  tune_run "$repo" 4
  assert_rc 0 "bin/tune on one shell app"
  assert_eq "$(cat "$repo/.ci-knobs")" "$id files=8 steps=1 batches=4" "the saved settings"
  assert_eq "$(wc -l <"$WORK/tune.log" | tr -d ' ')" 27 "the runs of the test step"
  grep -qE "^ +50 +3 +- +8 +1 +4 +- +-  fastest, saved$" "${LAST_LOG}" || die "bin/tune did not list its fastest setting: $(cat "${LAST_LOG}")"
  grep -qE "^ +102 +3 +- +4 +4 +4 +- +-  the formula$" "${LAST_LOG}" || die "bin/tune did not list the formula's setting: $(cat "${LAST_LOG}")"
}

skill_findings() {
  local root="$1" file name script
  for file in "$root"/.claude/skills/*/SKILL.md; do
    [ -f "$file" ] || continue
    name="${file%/SKILL.md}"
    name="${name##*/}"
    [ "$(awk 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } $1 == "name:" { print $2 }' "$file")" = "$name" ] ||
      echo "the $name skill is not named for its folder"
    awk 'NR > 1 && $0 == "---" { exit } $1 == "description:" && NF > 1 { found = 1 } END { exit !found }' "$file" ||
      echo "the $name skill has no description"
    while IFS= read -r script; do
      [ -x "$root/$script" ] || echo "the $name skill names $script, which is not a script here"
    done < <({ grep -oE 'bin/[A-Za-z_][A-Za-z0-9_-]*' "$file" || true; } | sort -u)
  done
}

test_skills() {
  say "every skill is named for its folder, says when to use it and names only scripts that exist"
  local found want plant="$WORK/skills"
  found="$(skill_findings "$BIN_STUBS")"
  [ -z "$found" ] || die "$found"
  mkdir -p "$plant/.claude/skills/tidy" "$plant/bin"
  printf '%s\n' '#!/usr/bin/env bash' >"$plant/bin/ci"
  chmod +x "$plant/bin/ci"
  printf '%s\n' '---' 'name: tidy-up' 'description:' '---' '' '# Tidy' '' "Run \`bin/ci\`, then \`bin/sweep\`." \
    >"$plant/.claude/skills/tidy/SKILL.md"
  want=$(printf '%s\n' "the tidy skill is not named for its folder" "the tidy skill has no description" \
    "the tidy skill names bin/sweep, which is not a script here")
  assert_eq "$(skill_findings "$plant")" "$want" "a planted skill"
}
