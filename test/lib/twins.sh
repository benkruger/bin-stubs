#!/usr/bin/env bash

wrapper_case() {
  local script="$1" dir="$WORK/wrapper"
  say "bin/$script hands its arguments to the dispatcher as the $script phase"
  mkdir -p "$dir"
  cp "$BIN_STUBS/bin/$script" "$dir/$script"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "dispatch %s\n" "$*"' >"$dir/_dispatch"
  chmod +x "$dir/_dispatch"
  expect_ok "$dir/$script" --one "two words"
  grep -qx "dispatch $script --one two words" "${LAST_LOG}" || die "bin/$script did not hand its arguments to the dispatcher"
}

test_wrapper_build() { wrapper_case build; }
test_wrapper_ci() { wrapper_case ci; }
test_wrapper_dependencies() { wrapper_case dependencies; }
test_wrapper_format() { wrapper_case format; }
test_wrapper_lint() { wrapper_case lint; }
test_wrapper_test() { wrapper_case test; }

test_stamp_rules() {
  say "bin/stamp-rules stamps a rule with the hash of its body"
  local rule="$WORK/rule.md" first
  run_log "$BIN_STUBS/bin/stamp-rules"
  assert_rc 2 "bin/stamp-rules with no rule"
  printf '# Rule\n\nA rule.\n\n\n' >"$rule"
  expect_ok "$BIN_STUBS/bin/stamp-rules" "$rule"
  grep -qE '^<!-- audited: [0-9a-f]{12} -->$' "$rule" || die "bin/stamp-rules wrote no stamp"
  [ "$(grep -c 'audited:' "$rule")" -eq 1 ] || die "bin/stamp-rules wrote more than one stamp"
  first="$(cat "$rule")"
  expect_ok "$BIN_STUBS/bin/stamp-rules" "$rule"
  assert_eq "$(cat "$rule")" "$first" "a rule stamped twice"
  printf 'More.\n' >>"$rule"
  expect_ok "$BIN_STUBS/bin/stamp-rules" "$rule"
  [ "$(cat "$rule")" != "$first" ] || die "bin/stamp-rules kept a stamp its body no longer matches"
}

test_one_app() {
  say "a one-app script refuses an app with no script of its name"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/py"
  printf '[project]\nname = "py"\n' >"$repo/py/pyproject.toml"
  run_log "$repo/bin/qa" py
  assert_rc 2 "bin/qa on an app with no qa script"
  grep -qx "bin/qa: a python app has no bin/qa" "${LAST_LOG}" || die "bin/qa did not say the app has no qa"
  run_log "$repo/bin/qa" nothing
  assert_rc 2 "bin/qa on a folder that is no app"
  grep -q "^usage: bin/qa \[app\] \[args...\]" "${LAST_LOG}" || die "bin/qa on a folder that is no app gave no usage"
}

quiet() {
  bash -c '. "$1"; shift; run_quiet "$@"' _ "$BIN_STUBS/bin/_rails/_run_quiet" "$@"
}

test_run_quiet() {
  say "Rails' run_quiet shows a step's output only when it fails"
  run_log quiet passes echo hidden
  assert_rc 0 "run_quiet on a passing step"
  grep -qx "  ✓ passes" "${LAST_LOG}" || die "run_quiet did not report a passing step"
  grep -q "hidden" "${LAST_LOG}" && die "run_quiet showed a passing step's output"
  run_log quiet breaks sh -c "echo shown; exit 3"
  assert_rc 3 "run_quiet on a failing step"
  grep -qx "  ✗ breaks" "${LAST_LOG}" || die "run_quiet did not report a failing step"
  grep -qx "shown" "${LAST_LOG}" || die "run_quiet hid a failing step's output"
  expect_ok forgetting quiet passes true
  run_log forgetting quiet breaks sh -c "exit 3"
  assert_rc 3 "run_quiet on a failing step bash forgot"
}

test_shell_scripts() {
  say "a shell app's scripts are its .sh and .bash files and its bash or sh shebang files"
  local repo got
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/node_modules" "$repo/lib"
  printf 'echo a\n' >"$repo/a.sh"
  printf 'echo b\n' >"$repo/lib/b.bash"
  printf '%s\n' '#!/usr/bin/env bash' 'echo c' >"$repo/c"
  printf '%s\n' '#!/bin/sh' 'echo d' >"$repo/d"
  printf '%s\n' '#!/usr/bin/env python3' 'print(1)' >"$repo/e"
  printf 'echo f\n' >"$repo/node_modules/f.sh"
  ln -s a.sh "$repo/link.sh"
  got="$(cd "$repo" && printf '%s\n' a.sh lib/b.bash c d e node_modules/f.sh link.sh |
    bash -c '. "$1"; shell_scripts' _ "$BIN_STUBS/bin/_shell/lib/scripts.sh")"
  assert_eq "$(printf '%s\n' "$got" | tr '\n' ' ')" "a.sh lib/b.bash c d " "the shell scripts of an app"
}

in_dir() {
  local dir="$1"
  shift
  (cd "$dir" && "$@")
}

test_pre_commit() {
  say "the pre-commit hook passes only a commit bin/commit made"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  run_log in_dir "$repo" "$BIN_STUBS/.githooks/pre-commit"
  assert_rc 1 "a commit with no marker"
  grep -q "commit with bin/commit <branch>, the message on its standard input;" "${LAST_LOG}" || die "the pre-commit hook passed a commit bin/commit did not make"
  printf 'nonce-1\n' >"$repo/.git/flow-commit-marker"
  run_log in_dir "$repo" env FLOW_COMMIT_NONCE=nonce-2 "$BIN_STUBS/.githooks/pre-commit"
  assert_rc 1 "a commit whose nonce does not match the marker"
  [ ! -e "$repo/.git/flow-commit-marker" ] || die "the pre-commit hook left its marker behind"
  printf 'nonce-1\n' >"$repo/.git/flow-commit-marker"
  expect_ok in_dir "$repo" env FLOW_COMMIT_NONCE=nonce-1 "$BIN_STUBS/.githooks/pre-commit"
}

check_case() {
  local name="$1" stubs="$WORK/date-stubs" pin holder
  say "checks/$name passes before its revisit date and fails from it"
  grep -qE '^pins=[a-z0-9@/._-]+$' "$BIN_STUBS/checks/$name" || die "checks/$name names no pin"
  grep -qE '^revisit=[0-9]{4}-[0-9]{2}-[0-9]{2}$' "$BIN_STUBS/checks/$name" || die "checks/$name holds no revisit date"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'echo 2000-01-01' >"$stubs/date"
  chmod +x "$stubs/date"
  expect_ok env PATH="$stubs:$PATH" "$BIN_STUBS/checks/$name"
  printf '%s\n' '#!/usr/bin/env bash' 'echo 2999-01-01' >"$stubs/date"
  run_log env PATH="$stubs:$PATH" "$BIN_STUBS/checks/$name"
  assert_rc 1 "checks/$name past its revisit date"
  grep -q "^checks/$name: revisit date .* reached" "${LAST_LOG}" || die "checks/$name did not say its date was reached"
  pin="$(sed -n 's/^pins=//p' "$BIN_STUBS/checks/$name")"
  holder="$(grep -oE 'test/lib/[a-z_]+\.sh' "${LAST_LOG}" | head -n 1)"
  grep -qF "\"$pin\": " "$BIN_STUBS/${holder:-no file}" || die "checks/$name sends the reader to ${holder:-no file}, which does not hold the $pin pin"
}

test_check_glob_latest() { check_case glob-latest; }
test_check_minimatch_latest() { check_case minimatch-latest; }
test_check_typescript_6_0() { check_case typescript-6.0; }

sources_case() {
  local lib="$1" dir="$WORK/sources" pair got want=""
  shift
  rm -rf "$dir"
  mkdir -p "$dir"
  git -C "$dir" init -q
  for pair in "$@"; do
    mkdir -p "$dir/$(dirname "${pair%% *}")" "$dir/$(dirname "${pair#* }")"
    printf '%s\n' '#!/usr/bin/env bash' 'echo source' >"$dir/${pair%% *}"
    : >"$dir/${pair#* }"
    want+="${pair%% *} > ${pair#* } < ${pair%% *}"$'\n'
  done
  got="$(cd "$dir" && bash -c '. "$1"; . "$2"; shift 2; for pair in "$@"; do
    printf "%s > %s < %s\n" "${pair%% *}" "$(test_for_source "${pair%% *}")" "$(source_for_test "${pair#* }")"; done' \
    _ "$BIN_STUBS/bin/lib/apps.sh" "$lib" "$@")"
  assert_eq "$got"$'\n' "$want" "the twins $lib maps"
}

test_sources_typescript() {
  say "TypeScript pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_typescript/lib/sources.sh" "src/a/b.ts tests/a/b.test.ts" "src/c.tsx tests/c.test.tsx" \
    "src/d.js tests/d.test.js" "src/e.mjs tests/e.test.ts" "lib/f.cjs tests/lib/f.test.cjs" "src/g.jsx tests/g.test.tsx" \
    "server.js tests/server.test.ts"
}

test_sources_svelte() {
  say "Svelte pairs each component and script with its test, in tests/ or beside it"
  sources_case "$BIN_STUBS/bin/_svelte/lib/sources.sh" "src/a/B.svelte tests/a/B.test.js" "src/C.svelte src/C.test.ts" \
    "src/d.svelte.js tests/d.svelte.test.js" "src/E.svelte tests/E.svelte.test.js" "src/E.js tests/E.test.js" \
    "src/f.ts src/f.spec.ts" "lib/g.js tests/lib/g.test.js"
  rm "$WORK/sources/tests/E.test.js"
  assert_eq "$(cd "$WORK/sources" && bash -c '. "$1"; source_for_test tests/E.test.js' _ "$BIN_STUBS/bin/_svelte/lib/sources.sh")" \
    src/E.js "the source a deleted test leaves without one"
}

test_sources_javascript() {
  say "JavaScript pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_javascript/lib/sources.sh" "src/a/b.js tests/a/b.test.js" "src/c.mjs tests/c.test.mjs" \
    "lib/d.js lib/test-d.js"
}

test_sources_python() {
  say "Python pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_python/lib/sources.sh" "src/a/b.py tests/a/test_b.py" "src/c.py tests/test_c.py"
}

coverage_probe() {
  bash -c '. "$1"; coverage_home; ruby "$2"' _ "$BIN_STUBS/bin/_rails/lib/coverage.sh" "$1"
}

test_coverage_rails() {
  say "Rails' coverage helper sends SimpleCov's results to the run folder"
  printf '%s\n' 'module SimpleCov' '  module Configuration' '    def coverage_path' "      'coverage'" '    end' '  end' \
    '  extend Configuration' 'end' 'print SimpleCov.coverage_path' >"$WORK/simplecov.rb"
  run_log coverage_probe "$WORK/simplecov.rb"
  assert_rc 0 "a Ruby run under the coverage helper"
  [[ "$(cat "${LAST_LOG}")" == "$BIN_TMP_RUN"/*/bin-rails-coverage.*/coverage ]] ||
    die "SimpleCov's results would land in $(cat "${LAST_LOG}"), not the run folder"
  printf '%s\n' 'module SimpleCov' '  module Configuration' '    def start = print("started")' '  end' '  extend Configuration' 'end' \
    'SimpleCov.start' >"$WORK/simplecov.rb"
  expect_ok coverage_probe "$WORK/simplecov.rb"
  assert_eq "$(cat "${LAST_LOG}")" "started" "a SimpleCov with no merge_subprocesses"
  printf '%s\n' 'class Odd' '  def self.name(_one)' "    raise 'no'" '  end' 'end' 'class Odd' 'end' 'print 1' >"$WORK/odd.rb"
  expect_ok coverage_probe "$WORK/odd.rb"
}

test_sources_rails() {
  say "Rails pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_rails/lib/sources.sh" "app/models/b.rb test/models/b_test.rb" "lib/c.rb test/lib/c_test.rb"
}

test_sources_shell() {
  say "shell pairs each script with its twin test"
  sources_case "$BIN_STUBS/bin/_shell/lib/sources.sh" "bin/tool test/bin/tool_test.sh" "lib/c.sh test/lib/c_test.sh"
}

lang_format() {
  local lang="$1" repo app
  say "$lang bin/format rewrites only what --check reports"
  committed_app
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" format --check "$(source_of "$lang")"
  formatted "$app" "$lang" && die "$lang format --check rewrote the source"
  expect_ok leaf "$app" "$lang" format "$(source_of "$lang")"
  formatted "$app" "$lang" || die "$lang format did not rewrite the source"
  expect_ok leaf "$app" "$lang" format --check --all
}

lang_dependencies() {
  local lang="$1" repo app
  say "$lang bin/dependencies installs what every other script needs"
  fresh_app
  case "$lang" in
    shell) ;;
    *)
      expect_fail leaf "$app" "$lang" test
      grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang test ran without its packages"
      ;;
  esac
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" test
}

test_shell_shared_folder() {
  say "shell bin/test hands every twin of a run one shared folder and removes it after"
  local lang=shell repo app record="$WORK/shared-seen" name
  fresh_app
  for name in one two; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$app/$name"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "[ -d \"\$BIN_TEST_SHARED\" ]" \
      "printf '%s\n' \"\$BIN_TEST_SHARED\" >>\"$record\"" >"$app/test/${name}_test.sh"
    chmod +x "$app/$name" "$app/test/${name}_test.sh"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "[ ! -e \"\${BIN_TEST_SHARED:-/none}/every-test\" ] || echo whole >>\"$record.whole\"" \
    >"$app/test/run"
  chmod +x "$app/test/run"
  expect_ok leaf "$app" "$lang" test --all
  assert_eq "$(wc -l <"$record" | tr -d ' ')" 2 "the twins that saw a shared folder"
  assert_eq "$(sort -u "$record" | wc -l | tr -d ' ')" 1 "the shared folders the twins saw"
  [ ! -e "$(head -n 1 "$record")" ] || die "shell bin/test left the twins' shared folder behind"
  assert_eq "$(cat "$record.whole")" whole "what test/run saw of a run of every test"
  rm "$record.whole"
  BIN_TEST_SHARED="" expect_ok leaf "$app" "$lang" test test/one_test.sh test/run
  [ ! -e "$record.whole" ] || die "shell bin/test told test/run that a named test was every test"
}

fake_cpus() {
  local real
  real="$(command -v getconf)"
  mkdir -p "$1"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "if [ \"\${1:-}\" = _NPROCESSORS_ONLN ]; then" \
    "  echo $2" '  exit 0' 'fi' "exec \"$real\" \"\$@\"" >"$1/getconf"
  chmod +x "$1/getconf"
}

test_shell_free_slot() {
  say "shell bin/test starts the next twin as soon as any running one ends"
  local lang=shell repo app stub="$WORK/two-cpus"
  fresh_app
  fake_cpus "$stub" 2
  meeting_twins "$WORK/last-started"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
}

swept_copy() {
  mkdir "$WORK"
  committed_app
  [ -d "$app" ] || die "committed_app made no copy of the shared app"
  sweep_work
}

test_copy_swept() {
  say "a test's copy of a shared app goes when its work folder goes"
  local shared="$WORK/shared" repo app
  mkdir -p "$shared/template-shell/template/repo.one/shell"
  WORK="$WORK/inner" lang=shell BIN_TEST_SHARED="$shared" TEMPLATE="$shared/template-shell/template/repo.one" swept_copy
  [ -d "$shared/copies" ] || die "the copy was not made beside the shared app"
  assert_eq "$(find "$shared/copies" -mindepth 1 | head -n 1)" "" "what a swept test left in the shared copies folder"
}

test_shell_lint_batches() {
  say "shell bin/lint runs shellcheck on every CPU and prints each batch whole, in order"
  local lang=shell repo app stub="$WORK/two-cpus" name
  fresh_app
  fake_cpus "$stub" 2
  for name in aa bb cc dd; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$app/$name"
    chmod +x "$app/$name"
  done
  cat >"$stub/shellcheck" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
: >"$MEET/$$"
for _ in $(seq 1 100); do
  [ "$(find "$MEET" -type f | wc -l)" -lt 2 ] || break
  sleep 0.1
done
[ "$(find "$MEET" -type f | wc -l)" -ge 2 ] || echo "shellcheck ran one batch at a time"
shift 3
printf 'checked %s\n' "$@"
case " $* " in
  *" cc "*)
    sleep 0.3
    exit 1
    ;;
esac
exit 2
EOF
  chmod +x "$stub/shellcheck"
  export MEET="$WORK/meet"
  mkdir "$MEET"
  run_log on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/lint" --all
  assert_rc 2 "shell bin/lint with one batch that exits 1 and one that exits 2"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf 'checked %s\n' aa add bb cc dd test/add_test.sh test/run)" "what shell bin/lint printed"
  fake_cpus "$stub" 1
  rm -r "$MEET"
  mkdir "$MEET"
  run_log on_cpus "$stub" BIN_KNOB_BATCHES=2 APP_DIR="$app" "$repo/bin/_shell/lint" --all
  unset MEET
  assert_rc 2 "shell bin/lint on one core with its batches knob at 2"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf 'checked %s\n' aa add bb cc dd test/add_test.sh test/run)" \
    "what shell bin/lint printed with its batches knob at 2"
}

meets() {
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ": >\"\$MEET/$1\"" "for _ in \$(seq 1 100); do" \
    "  [ ! -e \"\$MEET/$2\" ] || exit 0" '  sleep 0.1' 'done' "echo \"the $1 never ran beside the $2\" >&2" 'exit 1'
}

test_suite_beside_apps() {
  say "bin/ci and bin/test run the repo suite beside the apps, and bin/format runs it before them"
  local repo run words
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/a/test" "$repo/tests"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/a/test/run"
  meets suite app >"$repo/tests/run"
  meets app suite >"$repo/bin/_shell/ci"
  cp "$repo/bin/_shell/ci" "$repo/bin/_shell/test"
  chmod +x "$repo/a/test/run" "$repo/tests/run"
  export MEET="$WORK/meet"
  for run in "ci --a --suite" "test --a --suite" "ci --changed"; do
    read -r -a words <<<"$run"
    mkdir "$MEET"
    expect_ok "$repo/bin/${words[0]}" "${words[@]:1}"
    assert_eq "$(row_of suite "$(summary)")" "PASS" "the suite bin/$run ran beside its app"
    assert_eq "$(row_of a "$(summary)")" "PASS" "the app bin/$run ran beside its suite"
    rm -r "$MEET"
  done
  mkdir "$MEET"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'sleep 0.5' ": >\"\$MEET/suite\"" >"$repo/bin/_root-format"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "[ -e \"\$MEET/suite\" ]" >"$repo/bin/_shell/format"
  expect_ok "$repo/bin/format" --all
  assert_eq "$(row_of a "$(summary)")" "PASS" "the app bin/format ran after the suite"
  unset MEET
}

timed_twin() {
  printf '%s\n' '#!/usr/bin/env bash' "echo $2" >"$1/$2"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "echo $2 >>\"$3\"" "${@:4}" >"$1/test/$2_test.sh"
  chmod +x "$1/$2" "$1/test/$2_test.sh"
}

test_shell_longest_first() {
  say "shell bin/test starts the twins that took longest first, by the times its last full run saved"
  local lang=shell repo app stub="$WORK/one-cpu" seen="$WORK/started" times name before tab
  tab="$(printf '\t')"
  fresh_app
  fake_cpus "$stub" 1
  times="$(git -C "$app" rev-parse --path-format=absolute --git-common-dir)/test-times"
  for name in aa mm zz; do
    timed_twin "$app" "$name" "$seen"
  done
  printf '%s\t%s\t%s\n' 9 shell test/zz_test.sh 1 shell test/aa_test.sh 7 other test/aa_test.sh >"$times"
  printf 'not a time\n' >>"$times"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  assert_eq "$(tr '\n' ' ' <"$seen")" "mm zz aa " "the start order: a twin with no time, then the longest"
  for name in aa add mm zz; do
    grep -qE "^[0-9]+${tab}shell${tab}test/${name}_test\.sh\$" "$times" || die "a full run saved no time for $name: $(cat "$times")"
  done
  grep -qx "7${tab}other${tab}test/aa_test.sh" "$times" || die "a full run dropped another app's time"
  assert_eq "$(wc -l <"$times" | tr -d ' ')" 5 "the lines a full run left in the times file"

  timed_twin "$app" mm "$seen" 'sleep 1.1'
  timed_twin "$app" zz "$seen" 'exit 1'
  printf '%s\t%s\t%s\n' 9 shell test/zz_test.sh >"$times"
  expect_fail on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  grep -qx "9${tab}shell${tab}test/zz_test.sh" "$times" || die "a twin that failed lost its saved time: $(cat "$times")"
  grep -qE "^[1-9][0-9]*${tab}shell${tab}test/mm_test\.sh\$" "$times" || die "a twin that slept saved no seconds: $(cat "$times")"

  before="$(cat "$times")"
  expect_ok leaf "$app" "$lang" test test/aa_test.sh
  assert_eq "$(cat "$times")" "$before" "the times file after a run of one named twin"

  rm "$app/mm" "$app/test/mm_test.sh"
  timed_twin "$app" zz "$seen"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  grep -q "mm_test" "$times" && die "a full run kept the time of a twin that is gone"

  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stub/cut"
  chmod +x "$stub/cut"
  : >"$seen"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  assert_eq "$(tr '\n' ' ' <"$seen")" "aa zz " "the twins run when the order cannot be worked out"
  rm "$stub/cut" "$times"
  mkdir "$times"
  : >"$seen"
  expect_ok on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/test" --all
  assert_eq "$(tr '\n' ' ' <"$seen")" "aa zz " "the twins run when the times file cannot be read or written"
}

test_shell_format() { lang_format shell; }
test_python_dependencies() { lang_dependencies python; }
test_svelte_dependencies() { lang_dependencies svelte; }
test_rust_dependencies() { lang_dependencies rust; }
test_shell_dependencies() { lang_dependencies shell; }
