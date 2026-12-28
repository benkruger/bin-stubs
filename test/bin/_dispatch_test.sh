#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"
load changed_ci knobs open seeds stopping

dispatch_repo() {
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/python" "$repo/shell"
  seed_python "$repo/python"
  seed_shell "$repo/shell"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
}

test_dispatch() {
  say "dispatcher"
  local repo apps
  dispatch_repo
  expect_ok "$repo/bin/ci"
  local sum
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "PASS" "first python"
  assert_eq "$(row_of shell "$sum")" "PASS" "first shell"
  assert_eq "$(row_of suite "$sum")" "PASS" "first suite"
  grep -qE '^  python +: PASS \(([0-9]+m[0-9]{2}s|[0-9]+s)\)$' "${LAST_LOG}" || die "the summary did not time python"
  grep -qE '^  elapsed  : ([0-9]+m[0-9]{2}s|[0-9]+s)$' "${LAST_LOG}" || die "the summary has no elapsed time"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "second python"
  assert_eq "$(row_of shell "$sum")" "SKIP" "second shell"
  assert_eq "$(row_of suite "$sum")" "SKIP" "second suite"
  apps="$(passes_of "$repo" | grep -vF ./suite-)"
  echo "top" >"$repo/TOP.txt"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "foreign file left python"
  assert_eq "$(passes_of "$repo" | grep -vF ./suite-)" "$apps" "foreign file changed an app's hash"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "formatted"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "a commit that changed no file kept python's pass"
  assert_eq "$(row_of shell "$sum")" "SKIP" "a commit that changed no file kept shell's pass"
  assert_eq "$(row_of suite "$sum")" "SKIP" "a commit that changed no file kept the suite's pass"
  grep -qE '^\./suite-[0-9a-f]{64}$' <<<"$(passes_of "$repo")" || die "the suite saved no pass"
}

test_shared_passes() {
  say "every branch and worktree of a repo shares one store of saved passes"
  local repo wt="$WORK/shared-wt" sum
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/shell"
  seed_shell "$repo/shell"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "app"
  expect_ok "$repo/bin/ci"
  assert_eq "$(git -C "$repo" status --porcelain --ignored)" "" "the files bin/ci left in the work tree"
  git -C "$repo" worktree add -q -b side "$wt"
  expect_ok "$wt/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "SKIP" "a new worktree's app on the files main passed"
  assert_eq "$(row_of suite "$sum")" "SKIP" "a new worktree's suite on the files main passed"
  printf 'true\n' >>"$wt/shell/add"
  expect_ok "$wt/bin/ci"
  assert_eq "$(row_of shell "$(summary)")" "PASS" "a worktree's app after its file changed"
  git -C "$wt" commit -q -a -m "edit"
  git -C "$repo" merge -q --squash side
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "SKIP" "main's app on the files the branch passed"
  assert_eq "$(row_of suite "$sum")" "SKIP" "main's suite on the files the branch passed"
}

test_dispatch_select() {
  say "dispatcher picks apps by what changed"
  local repo sum
  dispatch_repo
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "formatted"
  expect_ok "$repo/bin/ci"
  echo "corpus" >"$repo/CLAUDE.md"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "corpus selects the suite"
  echo "corpus edit" >"$repo/CLAUDE.md"
  expect_ok "$repo/bin/ci" --changed
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "a corpus edit under bin/ci --changed selects the suite"
  grep -qE '^  python +: SKIP$' <<<"$sum" || die "a corpus edit under bin/ci --changed ran python"
  grep -qE '^  shell +: SKIP$' <<<"$sum" || die "a corpus edit under bin/ci --changed ran shell"
  git -C "$repo" add CLAUDE.md
  git -C "$repo" commit -q -m "corpus"
  expect_ok "$repo/bin/ci"
  printf '\n' >>"$repo/bin/_shell/build"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "edited shell script"
  assert_eq "$(row_of python "$sum")" "SKIP" "shell script left python"
  saying "$repo/tests/run" 'set -euo pipefail' 'echo "tests/run ran"'
  git -C "$repo" add tests/run
  git -C "$repo" commit -q -a -m "shell script"
  expect_ok "$repo/bin/ci"
  formatted_edit "$repo/shell" shell
  expect_ok "$repo/bin/ci" --changed
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "changed shell"
  assert_eq "$(row_of python "$sum")" "SKIP" "changed leaves python"
  assert_eq "$(row_of suite "$sum")" "PASS" "changed runs the suite"
  grep -q "tests/run ran" "${LAST_LOG}" || die "bin/ci --changed on an app edit did not run tests/run"
  expect_ok "$repo/bin/lint" --all
  assert_eq "$(row_of python "$(summary)")" "PASS" "bin/lint --all beside one dirty app ran every app"
  printf '#Heading\n' >"$repo/loose.md"
  expect_ok "$repo/bin/format" --all shell
  grep -qx "#Heading" "$repo/loose.md" || die "bin/format --all beside a named app rewrote a file outside it"
  rm "$repo/loose.md"
  printf '# Notes\n' >"$repo/notes.md"
  expect_ok "$repo/bin/ci" --changed --files
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' notes.md shell/add)" "bin/ci --changed --files at the root"
  rm "$repo/notes.md"
  expect_ok "$repo/bin/test" shell/test/add
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "filtered test"
  assert_eq "$(row_of python "$sum")" "SKIP" "filter withheld python"
  grep -qE '^  suite +: SKIP$' "${LAST_LOG}" || die "bin/test on an app's file ran the repo suite"
  expect_ok "$repo/bin/test" --python
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "PASS" "selected python"
  assert_eq "$(row_of shell "$sum")" "SKIP" "unselected dirty shell"
  grep -qE '^  shell +: SKIP$' "${LAST_LOG}" || die "the summary timed a target that did not run"
}

test_dispatch_paths() {
  say "the dispatcher sends each changed path to the app that owns it"
  local repo log
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir "$repo/tests"
  shell_app "$repo"
  shell_app "$repo/a"
  cat >"$repo/bin/_shell/build" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "$(git rev-parse --show-prefix)" = "" ]; then
  printf 'root\n' >>"$BUILT"
else
  printf '%s\n' "$(git rev-parse --show-prefix)" "$(git ls-files --others --exclude-standard -- .)" >>"$BUILT"
fi
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "apps"
  log="$WORK/built"
  export BUILT="$log"
  : >"$log"
  : >"$repo/a/notes"
  expect_ok "$repo/bin/build"
  assert_eq "$(tr '\n' ' ' <"$log")" "a/ notes " "a new file in app a"
  rm "$repo/a/notes"
  : >"$log"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/tests/twin"
  expect_ok "$repo/bin/build"
  assert_eq "$(tr '\n' ' ' <"$log")" "root " "a tests/ path with a root app"
  rm "$repo/tests/twin"
  : >"$log"
  printf '# Notes\n' >"$repo/README.md"
  expect_ok "$repo/bin/build"
  grep -qx "bin/build: nothing it checks changed" "${LAST_LOG}" || die "bin/build on a README edit did not say it had nothing to run"
  [ ! -s "$log" ] || die "bin/build ran an app for a README edit"
  rm "$repo/README.md"
  : >"$log"
  printf 'loose\n' >"$repo/loose.txt"
  expect_ok "$repo/bin/build"
  assert_eq "$(tr '\n' ' ' <"$log")" "root " "a root-level path with a root app"
  rm "$repo/loose.txt"
  shell_app "$repo/dist"
  : >"$log"
  expect_ok "$repo/bin/build" --all
  grep -qE '^  dist +:' "${LAST_LOG}" && die "the dispatcher ran a git-ignored folder as an app"
  grep -qx "dist/" "$log" && die "a git-ignored folder's build ran"
  rm -r "$repo/dist"
  unset BUILT
}

test_dispatch_path_args() {
  say "a path argument selects the app that owns it"
  local repo sum form want step
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo" shell
  stub_suite "$repo"
  shell_app "$repo/a"
  shell_app "$repo/b"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "apps"
  printf 'dirty\n' >"$repo/a/notes"
  expect_ok "$repo/bin/test" b/test/run
  sum="$(summary)"
  assert_eq "$(row_of b "$sum")" "PASS" "the app a path argument names"
  assert_eq "$(row_of a "$sum")" "SKIP" "a dirty app no path argument names"
  for form in b b/ ./b/test/run; do
    expect_ok "$repo/bin/test" "$form"
    sum="$(summary)"
    assert_eq "$(row_of b "$sum")" "PASS" "bin/test $form"
    assert_eq "$(row_of a "$sum")" "SKIP" "bin/test $form left a"
    grep -qxF "ran b with: " "${LAST_LOG}" || die "bin/test $form did not run b's test/run with no arguments"
  done
  printf '%s\n' '#!/usr/bin/env bash' "echo \"\$1\"" >"$repo/x.sh"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/a/x.sh"
  expect_fail "$repo/bin/lint" x.sh
  grep -qx "bin/lint: no app owns x.sh" "${LAST_LOG}" || die "bin/lint on a file no app owns did not say so"
  grep -q "SC2086" "${LAST_LOG}" && die "bin/lint x.sh linted another app's x.sh"
  rm "$repo/x.sh" "$repo/a/x.sh"
  shell_app "$repo"
  expect_ok "$repo/bin/test" test/run
  sum="$(summary)"
  assert_eq "$(row_of root "$sum")" "PASS" "the root app a root path names"
  assert_eq "$(row_of a "$sum")" "SKIP" "a named app given a root path"
  assert_eq "$(row_of b "$sum")" "SKIP" "another named app given a root path"
  assert_eq "$(row_of suite "$sum")" "SKIP" "the repo suite beside a root path"
  for form in a/test/run test/run; do
    expect_ok "$repo/bin/ci" "$form"
    grep -q "unknown argument" "${LAST_LOG}" && die "bin/ci $form handed its path to an app's ci"
    want=a
    [ "$form" != test/run ] || want=root
    assert_eq "$(row_of "$want" "$(summary)")" "PASS" "the app bin/ci $form names"
  done
  expect_ok "$repo/bin/test" --b --grep foo
  grep -qx "ran b with: --grep foo" "${LAST_LOG}" || die "a picked app beside a root app lost its options"
  expect_ok "$repo/bin/test" --all --grep foo
  grep -qx "ran b with: --grep foo" "${LAST_LOG}" || die "bin/test --all with an option's value skipped app b"
  assert_eq "$(row_of a "$(summary)")" "PASS" "app a under bin/test --all with an option's value"
  printf '%s\n' '#!/usr/bin/env bash' 'if true; then' >"$repo/bad.sh"
  cp "$repo/bad.sh" "$repo/a/bad.sh"
  step=lint
  for form in . ./; do
    expect_fail "$repo/bin/$step" "$form"
    sum="$(summary)"
    assert_eq "$(row_of root "$sum")" "FAIL" "bin/$step $form on the root app"
    assert_eq "$(row_of a "$sum")" "FAIL" "bin/$step $form on app a"
    assert_eq "$(row_of b "$sum")" "PASS" "bin/$step $form on app b"
    grep -q "bad.sh" "${LAST_LOG}" || die "bin/$step $form failed on something other than the planted file"
    step=build
  done
  rm "$repo/bad.sh" "$repo/a/bad.sh"
  rm -r "$repo/test"
  expect_ok "$repo/bin/test" b/test/run --grep foo
  grep -qx "ran b with: --grep foo" "${LAST_LOG}" || die "a named app with no root app beside it lost an option's value"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "notes"
  git -C "$repo" mv a/notes b/notes
  expect_ok "$repo/bin/test"
  sum="$(summary)"
  assert_eq "$(row_of a "$sum")" "PASS" "the app a rename moved a file out of"
  assert_eq "$(row_of b "$sum")" "PASS" "the app a rename moved a file into"
}

test_jobs() {
  mac_only test_jobs || return 0
  say "the dispatcher takes --jobs for itself, refuses 0 and shows its progress on a terminal"
  local repo
  jobs_repo
  expect_ok "$repo/bin/build" --jobs 2
  grep -q -- "--jobs" "$RUNNING.args" && die "the dispatcher passed --jobs to an app"
  expect_fail "$repo/bin/build" --jobs 0
  grep -q "takes a whole number of at least 1" "${LAST_LOG}" || die "--jobs 0 was accepted"
  run_log script -q /dev/null "$repo/bin/build" --jobs 2
  grep -q "bin/build: [0-9]/5 apps done, 0m0[0-9]s" "${LAST_LOG}" || die "the dispatcher showed no progress on a terminal"
  unset RUNNING
}

test_interrupt() {
  say "Ctrl-C stops every process the dispatcher started"
  local repo home sig
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  shell_app "$repo/a"
  shell_app "$repo/b"
  slow_to_stop "$repo/bin/_shell/build"
  mkdir "$repo/tests"
  slow_to_stop "$repo/tests/run"
  home="$(tmp_home "$repo")"
  for sig in INT HUP; do
    stopped_clean "bin/ci" "$sig" "$home" 9 "$repo/bin/ci" --jobs 2
  done
  slow_git_interrupt "$repo" "diff -z" lint "while listing the changed files"
  slow_git_interrupt "$repo" "add -u" ci "while hashing an app's tree"
}

slow_git_interrupt() {
  local repo="$1" on="$2" phase="$3" when="$4" stubs="$WORK/slow-git"
  saying "$stubs/git" "case \" \$* \" in" "  *\" $on \"*)" "    echo \"\$\$\" >>\"\$PIDS\"" '    exec sleep 60' '    ;;' 'esac' \
    "exec \"$(command -v git)\" \"\$@\""
  stopped_clean "bin/$phase $when" INT "$(tmp_home "$repo")" 1 env PATH="$stubs:$PATH" "$repo/bin/$phase"
}

test_root_app() {
  say "root app excludes sibling folders"
  local repo saved
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  seed_python "$repo"
  mkdir -p "$repo/ios/Sources/App"
  : >"$repo/ios/Package.swift"
  echo "public func other() {}" >"$repo/ios/Sources/App/Other.swift"
  expect_ok leaf "$repo" python dependencies
  expect_ok "$repo/bin/_python/format" --all
  expect_ok "$repo/bin/_python/ci"
  saved="$(passes_of "$repo")"
  echo "public func more() {}" >>"$repo/ios/Sources/App/Other.swift"
  expect_ok "$repo/bin/_python/ci"
  grep -q "sentinel written" "${LAST_LOG}" && die "sibling ios edit rewrote the root sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "root hash changed"
  mkdir -p "$repo/checks"
  printf 'def pin() -> int:\n    return 1\n' >"$repo/checks/pin.py"
  expect_ok "$repo/bin/_python/ci"
  grep -q "sentinel written" "${LAST_LOG}" || die "the root app kept its pass after a check it lints changed"
}

test_root_paths() {
  say "a root app's named paths reach the repo suite for what the app cannot handle"
  local repo phase path
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  printf '[project]\nname = "root"\n' >"$repo/pyproject.toml"
  : >"$repo/main.py"
  for phase in format test; do
    saying "$repo/bin/_python/$phase" "echo \"LEAF $phase args=[\$*]\""
  done
  mkdir -p "$repo/docs" "$repo/tools" "$repo/notes"
  printf '#Heading\n' >"$repo/docs/x.md"
  printf '#Heading\n' >"$repo/notes/y.md"
  printf '%s\n' 'if true;then' 'echo   "tests"' 'fi' >"$repo/tests/x.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'if true;then' 'echo   "tools"' 'fi' >"$repo/tools/go"
  for path in docs/x.md notes tests/x.sh tools/go; do
    expect_ok "$repo/bin/format" "$path"
    assert_eq "$(row_of suite "$(summary)")" "PASS" "the repo suite under a root app given $path"
    assert_eq "$(row_of root "$(summary)")" "PASS" "the root app given $path"
  done
  grep -qx "# Heading" "$repo/docs/x.md" || die "bin/format left a root app's Markdown file unformatted"
  grep -qx "# Heading" "$repo/notes/y.md" || die "bin/format left Markdown in a root app's folder unformatted"
  grep -qx "if true; then" "$repo/tests/x.sh" || die "bin/format left a root app's bash script unformatted"
  grep -qx "if true; then" "$repo/tools/go" || die "bin/format left a root app's bash script by shebang unformatted"
  printf '#Heading\n' >"$repo/notes/y.md"
  expect_ok "$repo/bin/format" . docs/x.md
  grep -qx "# Heading" "$repo/notes/y.md" || die "bin/format . beside a named path formatted only that path"
  printf '#Heading\n' >"$repo/notes/y.md"
  expect_fail "$repo/bin/format" docs/typo.md
  grep -qxF "bin/format: no such file or folder: docs/typo.md" "${LAST_LOG}" || die "bin/format passed a path that names nothing"
  grep -qx "#Heading" "$repo/notes/y.md" || die "bin/format given a missing path rewrote the repo"
  printf '# Heading\n' >"$repo/notes/y.md"
  expect_ok "$repo/bin/test" docs/x.md
  assert_eq "$(row_of suite "$(summary)")" "SKIP" "the repo suite given a root app's Markdown file to test"
  for path in tests tests/ ./tests; do
    expect_ok "$repo/bin/test" "$path"
    assert_eq "$(row_of root "$(summary)")" "PASS" "the root app given its folder $path to test"
    grep -qxF "LEAF test args=[tests]" "${LAST_LOG}" || die "bin/test $path did not hand the root app its tests folder"
    expect_ok "$repo/bin/format" "$path"
    assert_eq "$(row_of root "$(summary)")" "PASS" "the root app given its folder $path to format"
  done
  mkdir -p "$repo/.claude"
  printf '{}\n' >"$repo/.claude/settings.json"
  expect_ok "$repo/bin/format" .claude/settings.json
  grep -qxF "LEAF format args=[.claude/settings.json]" "${LAST_LOG}" || die "bin/format kept a root app from the agent settings it formats"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "settled"
  printf '{ }\n' >"$repo/.claude/settings.json"
  expect_ok "$repo/bin/test"
  assert_eq "$(row_of root "$(summary)")" "PASS" "the root app after only the agent settings changed"
  printf '{}\n' >"$repo/.claude/settings.json"
  printf '# Rule\n' >"$repo/.claude/rule.md"
  expect_ok "$repo/bin/test"
  assert_eq "$(row_of root "$(summary)")" "SKIP" "the root app after only a rule changed"
  saying "$repo/checks/pass" "revisit=$(date +%F)"
  printf '# Repo\n' >"$repo/CLAUDE.md"
  expect_ok "$repo/bin/test" checks/pass tests/x.sh
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the repo suite given a check beside a root app's path"
  grep -qxF "LEAF test args=[tests/x.sh]" "${LAST_LOG}" || die "bin/test handed the root app a check meant for the suite"
  expect_ok "$repo/bin/format" CLAUDE.md tests/x.sh
  grep -qxF "LEAF format args=[tests/x.sh]" "${LAST_LOG}" || die "bin/format handed the root app a file meant for the suite"
  mkdir -p "$repo/web"
  printf '{}\n' >"$repo/web/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  saying "$repo/bin/_typescript/test" "echo \"WEB test args=[\$*]\""
  for path in tests/x.sh::case tests/x.sh:2; do
    expect_ok "$repo/bin/test" "$path"
    grep -qxF "LEAF test args=[$path]" "${LAST_LOG}" || die "bin/test did not hand the root app its test $path"
    assert_eq "$(row_of web "$(summary)")" "SKIP" "a nested app given the root app's test $path"
  done
  expect_ok "$repo/bin/test" -k web
  grep -qxF "LEAF test args=[-k web]" "${LAST_LOG}" || die "bin/test read an option's value as the app it names"
  grep -qxF "WEB test args=[-k web]" "${LAST_LOG}" || die "bin/test dropped an option's value from a nested app"
  mkdir -p "$repo/api/config"
  printf "source 'https://rubygems.org'\n" >"$repo/api/Gemfile"
  : >"$repo/api/config/application.rb"
  saying "$repo/bin/_rails/test" "echo \"API test args=[\$*]\""
  printf 'def test_a() -> None:\n    pass\n' >"$repo/tests/test_a.py"
  expect_ok "$repo/bin/test" -s tests/test_a.py
  grep -qxF "LEAF test args=[-s tests/test_a.py]" "${LAST_LOG}" ||
    die "bin/test read the path after -s as a value its owner's language gives the option none"
  grep -q "API test" "${LAST_LOG}" && die "bin/test sent a root app's path after -s to a Rails app"
  return 0
}

test_changed_empty() {
  say "bin/ci --changed on a clean tree"
  local repo
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  git -C "$repo" add bin
  git -C "$repo" commit -q -m "bin"
  expect_ok "$repo/bin/ci" --changed
  grep -q "nothing dirty" "${LAST_LOG}" || die "missing nothing-dirty line"
  mkdir -p "$repo/app"
  printf '0123456789ab alone 5\n' >"$repo/app/.ci-timeout"
  printf '0123456789ab alone 5\n' >"$repo/.ci-timeout"
  expect_ok "$repo/bin/ci" --changed
  grep -q "nothing dirty" "${LAST_LOG}" || die "bin/ci --changed counted a .ci-timeout as a change"
}

unprimed_line() {
  run_log "$1/bin/$2"
  assert_rc 1 "bin/$2 with $3"
  assert_eq "$(cat "${LAST_LOG}")" "bin/$2: $3; prime this repo again" "all bin/$2 printed"
}

test_dispatch_unprimed() {
  say "bin/ci fails an app whose language's scripts are missing"
  local repo phase
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^bin/' shell
  stub_suite "$repo"
  mkdir -p "$repo/tool" "$repo/web"
  seed_shell "$repo/tool"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of tool "$(summary)")" "PASS" "a shell app in a repo that holds only shell's scripts"

  printf '{}\n' >"$repo/web/package.json"
  for phase in ci lint test dependencies; do
    unprimed_line "$repo" "$phase" "web is a javascript app and bin/_javascript is missing"
  done
  rm -r "$repo/web"
  printf '[project]\nname = "root"\n' >"$repo/pyproject.toml"
  : >"$repo/main.py"
  unprimed_line "$repo" ci "the root is a python app and bin/_python is missing"
  rm "$repo/pyproject.toml"
  chmod -x "$repo/bin/_shell/lint"
  unprimed_line "$repo" lint "tool is a shell app and bin/_shell/lint is not executable"
  rm "$repo/bin/_shell/lint"
  unprimed_line "$repo" lint "tool is a shell app and bin/_shell/lint is missing"
  expect_ok "$repo/bin/build"
}

test_main_kept_clean() {
  say "every step refuses edits made on main once it holds bin/start, and runs them on a branch"
  local repo phase
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo" shell
  stub_suite "$repo"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m primed
  expect_ok "$repo/bin/ci"
  printf 'stray\n' >"$repo/stray.txt"
  for phase in ci format lint build test dependencies; do
    run_log "$repo/bin/$phase"
    assert_rc 1 "bin/$phase with an edit on main"
    grep -qF "bin/$phase: main has uncommitted changes" "${LAST_LOG}" || die "bin/$phase did not say what it refused"
    grep -qxF '?? stray.txt' "${LAST_LOG}" || die "bin/$phase did not name the edited file"
  done
  : >"$repo/.git/SQUASH_MSG"
  expect_ok "$repo/bin/ci"
  rm "$repo/.git/SQUASH_MSG"
  git -C "$repo" switch -q -c work
  expect_ok "$repo/bin/ci"
}

test_dispatch_changed_ci() {
  say "bin/ci --changed runs the suite and the changed app, writes no records, and plain bin/ci runs everything"
  local repo sum order="$WORK/order" saved
  dispatch_repo
  saying "$repo/tests/run" 'set -euo pipefail' "echo suite >>\"$order\""
  mv "$repo/bin/_shell/ci" "$repo/bin/_shell/ci.real"
  saying "$repo/bin/_shell/ci" "echo shell >>\"$order\"" "exec \"\$(dirname \"\$0\")/ci.real\" \"\$@\""
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "formatted"
  expect_ok "$repo/bin/ci"
  saved="$(passes_of "$repo")"
  grep -qF ./suite- <<<"$saved" || die "plain bin/ci did not write the suite's record"
  grep -qF ./format- <<<"$saved" || die "plain bin/ci did not write an app's records"
  formatted_edit "$repo/shell" shell
  : >"$order"
  expect_ok "$repo/bin/ci" --changed
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "bin/ci --changed suite status"
  assert_eq "$(row_of shell "$sum")" "PASS" "bin/ci --changed changed app status"
  assert_eq "$(row_of python "$sum")" "SKIP" "bin/ci --changed unchanged app status"
  assert_eq "$(sort "$order" | tr '\n' ' ')" "shell suite " "what bin/ci --changed ran"
  assert_eq "$(passes_of "$repo")" "$saved" "bin/ci --changed wrote a sentinel"
  expect_ok "$repo/bin/ci" --changed --files
  assert_eq "$(cat "${LAST_LOG}")" "shell/add" "bin/ci --changed --files"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "plain bin/ci suite after bin/ci --changed"
  assert_eq "$(row_of shell "$sum")" "PASS" "plain bin/ci shell after bin/ci --changed"
}

jobs_repo() {
  local name
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  for name in a b c d e; do
    shell_app "$repo/$name"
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

test_knob_apps() {
  say "the dispatcher takes apps at once from its knob, and --jobs wins over the knob"
  local repo id
  jobs_repo
  expect_ok env BIN_KNOB_APPS=2 "$repo/bin/build"
  assert_eq "$(most_at_once)" 2 "the most apps ran at once with the knob at 2"
  : >"$RUNNING.counts"
  expect_ok env BIN_KNOB_APPS=5 "$repo/bin/build" --jobs 2
  assert_eq "$(most_at_once)" 2 "the most apps ran at once with --jobs 2 and the knob at 5"
  id="$("$repo/bin/_ci-timeout" --machine)"
  [ -n "$id" ] || die "this machine gave bin/_ci-timeout no id"
  printf '%s apps=3\n' "$id" >"$repo/.ci-knobs"
  : >"$RUNNING.counts"
  expect_ok env -u BIN_KNOB_APPS -u BIN_KNOBS_READ "$repo/bin/build"
  assert_eq "$(most_at_once)" 3 "the most apps ran at once with 3 saved for this computer"
  unset RUNNING
}

test_dispatch_named_app() {
  say "bin/dependencies runs the one app it is given, only bin/ci takes --changed, and --files needs --changed"
  local repo sum
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo" shell
  stub_suite "$repo"
  shell_app "$repo/a"
  shell_app "$repo/b"
  run_log "$repo/bin/lint" --changed
  assert_rc 2 "bin/lint --changed"
  grep -qxF "bin/lint: --changed is only for bin/ci" "${LAST_LOG}" || die "bin/lint did not refuse --changed"
  run_log "$repo/bin/ci" --files
  assert_rc 2 "bin/ci --files alone"
  grep -qxF "bin/ci: --files requires --changed" "${LAST_LOG}" || die "bin/ci took --files without --changed"
  shell_app "$repo"
  expect_ok "$repo/bin/dependencies" a
  sum="$(summary)"
  assert_eq "$(row_of a "$sum")" "PASS" "the app bin/dependencies names"
  assert_eq "$(row_of b "$sum")" "SKIP" "another app under bin/dependencies a"
  assert_eq "$(row_of root "$sum")" "SKIP" "the root app under bin/dependencies a"
}

test_duration() {
  say "the summary shows a time of a minute or more in minutes"
  local body
  body="$(sed -n -e '/^hit_() /p' -e '/^duration() {$/,/^}$/p' "$BIN_STUBS/bin/_dispatch")"
  assert_eq "$(bash -c "$body"$'\nduration 59\nduration 125' | tr '\n' ' ')" "59s 2m05s " "the times shown"
}

test_dispatch_tool_args() {
  say "bin/test hands everything after -- to the test tool"
  local repo app args words
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  saying "$repo/tests/run" 'exit 0'
  for app in api web; do
    shell_app "$repo/$app"
  done
  for args in "--api -- --only web" "api -- --only web" "--api -- --web --jobs none --force" "--api -- --changed ./web" \
    "api -- --all test/run"; do
    read -ra words <<<"$args"
    expect_ok "$repo/bin/test" "${words[@]}"
    grep -qxF "ran api with: ${args#*-- }" "${LAST_LOG}" || die "bin/test $args changed what follows --"
    grep -q "ran web" "${LAST_LOG}" && die "bin/test $args ran an app named after --"
  done
  expect_ok "$repo/bin/test" -- web
  for app in api web; do
    grep -qxF "ran $app with: web" "${LAST_LOG}" || die "bin/test -- web left out the $app app"
  done
  return 0
}

meets() {
  saying "$3" 'set -euo pipefail' ": >\"\$MEET/$1\"" "for _ in \$(seq 1 100); do" \
    "  [ ! -e \"\$MEET/$2\" ] || exit 0" '  sleep 0.1' 'done' "echo \"the $1 never ran beside the $2\" >&2" 'exit 1'
}

test_suite_beside_apps() {
  say "bin/ci and bin/test run the repo suite beside the apps, and bin/format runs it before them"
  local repo run words
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  shell_app "$repo/a"
  meets suite app "$repo/tests/run"
  meets app suite "$repo/bin/_shell/ci"
  cp "$repo/bin/_shell/ci" "$repo/bin/_shell/test"
  export MEET="$WORK/meet"
  for run in ci "test --all" "ci --changed"; do
    read -r -a words <<<"$run"
    mkdir "$MEET"
    expect_ok "$repo/bin/${words[0]}" "${words[@]:1}"
    assert_eq "$(row_of suite "$(summary)")" "PASS" "the suite bin/$run ran beside its app"
    assert_eq "$(row_of a "$(summary)")" "PASS" "the app bin/$run ran beside its suite"
    rm -r "$MEET"
  done
  mkdir "$MEET"
  saying "$repo/bin/_root-format" 'set -euo pipefail' 'sleep 0.5' ": >\"\$MEET/suite\""
  saying "$repo/bin/_shell/format" "[ -e \"\$MEET/suite\" ]"
  expect_ok "$repo/bin/format" --all
  assert_eq "$(row_of a "$(summary)")" "PASS" "the app bin/format ran after the suite"
  unset MEET
}

run_tests test_dispatch test_shared_passes test_dispatch_select test_dispatch_paths test_dispatch_path_args test_dispatch_tool_args test_changed_empty test_jobs test_interrupt test_root_app test_root_paths test_dispatch_changed_ci test_suite_beside_apps test_knob_apps test_dispatch_unprimed test_main_kept_clean test_dispatch_named_app test_duration
