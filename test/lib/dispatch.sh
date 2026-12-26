#!/usr/bin/env bash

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
  printf 'true\n' >>"$repo/shell/add"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "edited shell"
  assert_eq "$(row_of python "$sum")" "SKIP" "python untouched"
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
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "clean tree python"
  assert_eq "$(row_of shell "$sum")" "SKIP" "clean tree shell"
  assert_eq "$(row_of suite "$sum")" "SKIP" "clean tree suite"
  passes_of "$repo" | grep -qE '^\./suite-[0-9a-f]{64}$' || die "the suite saved no pass"
  expect_ok "$repo/bin/ci" --clean
  printf 'true\n' >>"$repo/shell/add"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "PASS" "a clean app that never passed, beside a dirty one"
  expect_ok "$repo/bin/ci" --clean
  assert_eq "$(passes_of "$repo")" "" "the saved passes bin/ci --clean left beside a dirty app"
  expect_ok "$repo/bin/ci"
  expect_ok "$repo/bin/ci" --clean
  assert_eq "$(passes_of "$repo")" "" "the saved passes bin/ci --clean left"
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
  git -C "$repo" switch -q --detach
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of shell "$(summary)")" "SKIP" "an app on a detached HEAD holding the files main passed"
}

test_dispatch_select() {
  say "dispatcher picks apps by what changed"
  local repo sum
  dispatch_repo
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "formatted"
  expect_ok "$repo/bin/ci"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "SKIP" "second suite"
  echo "corpus" >"$repo/CLAUDE.md"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "corpus selects the suite"
  echo "corpus edit" >"$repo/CLAUDE.md"
  expect_ok "$repo/bin/ci" --changed
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "a corpus edit under bin/ci --changed selects the suite"
  printf '%s\n' "$sum" | grep -qE '^  python +: SKIP$' || die "a corpus edit under bin/ci --changed ran python"
  printf '%s\n' "$sum" | grep -qE '^  shell +: SKIP$' || die "a corpus edit under bin/ci --changed ran shell"
  git -C "$repo" add CLAUDE.md
  git -C "$repo" commit -q -m "corpus"
  expect_ok "$repo/bin/ci"
  printf '\n' >>"$repo/bin/_shell/build"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "edited shell script"
  assert_eq "$(row_of python "$sum")" "SKIP" "shell script left python"
  mkdir -p "$repo/tests"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo "tests/run ran"' >"$repo/tests/run"
  chmod +x "$repo/tests/run"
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
  expect_ok "$repo/bin/ci" --changed --shell --files
  assert_eq "$(cat "${LAST_LOG}")" "shell/add" "bin/ci --changed --shell --files"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/bin/extra"
  expect_ok "$repo/bin/ci" --changed --suite --files
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' bin/extra notes.md)" "bin/ci --changed --suite --files with no root app"
  rm "$repo/notes.md" "$repo/bin/extra"
  expect_ok "$repo/bin/test" shell/test/add
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "filtered test"
  assert_eq "$(row_of python "$sum")" "SKIP" "filter withheld python"
  grep -qE '^  suite +: SKIP$' "${LAST_LOG}" || die "bin/test on an app's file ran the repo suite"
  expect_ok "$repo/bin/ci" --force --python --suite
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "PASS" "selected python"
  assert_eq "$(row_of suite "$sum")" "PASS" "selected suite"
  assert_eq "$(row_of shell "$sum")" "SKIP" "unselected dirty shell"
  grep -qE '^  shell +: SKIP$' "${LAST_LOG}" || die "the summary timed a target that did not run"
}

test_dispatch_paths() {
  say "the dispatcher sends each changed path to the app that owns it"
  local repo log
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/test" "$repo/a/test" "$repo/tests"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/test/run"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/a/test/run"
  chmod +x "$repo/test/run" "$repo/a/test/run"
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
  : >"$repo/a/naïve"
  expect_ok "$repo/bin/build"
  assert_eq "$(tr '\n' ' ' <"$log")" "a/ naïve " "a non-ASCII name in app a"
  rm "$repo/a/naïve"
  : >"$log"
  : >"$repo/a/two"$'\n'"lines"
  expect_ok "$repo/bin/build"
  assert_eq "$(head -n 1 "$log")" "a/" "a name with a line break in app a"
  rm "$repo/a/two"$'\n'"lines"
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
  mkdir -p "$repo/dist/test"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/dist/test/run"
  chmod +x "$repo/dist/test/run"
  : >"$log"
  expect_ok "$repo/bin/build" --force
  grep -qE '^  dist +:' "${LAST_LOG}" && die "the dispatcher ran a git-ignored folder as an app"
  grep -qx "dist/" "$log" && die "a git-ignored folder's build ran"
  rm -r "$repo/dist"
  unset BUILT
  printf '%s\n' '#!/usr/bin/env bash' 'kill -KILL 0' >"$repo/bin/_shell/build"
  printf 'x\n' >"$repo/a/x.txt"
  expect_fail perl -e 'setpgrp(0, 0); exec @ARGV' "$repo/bin/build"
  assert_eq "$(row_of a "$(summary)")" "FAIL" "an app whose run left no result"
  run_log within 60 env BIN_KNOB_APPS=1 "$repo/bin/build"
  assert_rc 1 "bin/build, one app at a time, with two apps that each kill their own run"
  assert_eq "$(row_of root "$(summary)") $(row_of a "$(summary)")" "FAIL FAIL" "two apps that each kill their own run, one at a time"
}

test_dispatch_path_args() {
  say "a path argument selects the app that owns it"
  local repo app sum form want args step
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo" shell
  stub_suite "$repo"
  for app in a b; do
    mkdir -p "$repo/$app/test"
    printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/$app/test/run"
    chmod +x "$repo/$app/test/run"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "apps"
  printf 'dirty\n' >"$repo/a/notes"
  expect_ok "$repo/bin/test" b/test/run
  sum="$(summary)"
  assert_eq "$(row_of b "$sum")" "PASS" "the app a path argument names"
  assert_eq "$(row_of a "$sum")" "SKIP" "a dirty app no path argument names"
  cat >"$repo/b/test/run" <<'EOF'
#!/usr/bin/env bash
echo "ran b with: $*"
EOF
  for form in b b/ ./b/test/run "$repo/b/test/run"; do
    expect_ok "$repo/bin/test" "$form"
    sum="$(summary)"
    assert_eq "$(row_of b "$sum")" "PASS" "bin/test $form"
    assert_eq "$(row_of a "$sum")" "SKIP" "bin/test $form left a"
    grep -qxF "ran b with: " "${LAST_LOG}" || die "bin/test $form did not run b's test/run with no arguments"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/b/test/run"
  printf '%s\n' '#!/usr/bin/env bash' "echo \"\$1\"" >"$repo/x.sh"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/a/x.sh"
  expect_fail "$repo/bin/lint" x.sh
  grep -qx "bin/lint: no app owns x.sh" "${LAST_LOG}" || die "bin/lint on a file no app owns did not say so"
  grep -q "SC2086" "${LAST_LOG}" && die "bin/lint x.sh linted another app's x.sh"
  rm "$repo/x.sh" "$repo/a/x.sh"
  mkdir -p "$repo/test"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/test/run"
  chmod +x "$repo/test/run"
  expect_ok "$repo/bin/test" --force test/run
  sum="$(summary)"
  assert_eq "$(row_of root "$sum")" "PASS" "the root app a root path names"
  assert_eq "$(row_of a "$sum")" "SKIP" "a named app given a root path"
  assert_eq "$(row_of b "$sum")" "SKIP" "another named app given a root path"
  assert_eq "$(row_of suite "$sum")" "SKIP" "the repo suite beside a forced root path"
  for form in a/test/run "--clean a/test/run" "--clean test/run"; do
    read -ra args <<<"$form"
    expect_ok "$repo/bin/ci" "${args[@]}"
    grep -q "unknown argument" "${LAST_LOG}" && die "bin/ci $form handed its path to an app's ci"
    want=a
    [ "${args[1]-}" != test/run ] || want=root
    assert_eq "$(row_of "$want" "$(summary)")" "PASS" "the app bin/ci $form names"
  done
  printf '%s\n' '#!/usr/bin/env bash' "echo \"ran b with: \$*\"" >"$repo/b/test/run"
  expect_ok "$repo/bin/test" --b --grep foo
  grep -qx "ran b with: --grep foo" "${LAST_LOG}" || die "a picked app beside a root app lost its options"
  expect_ok "$repo/bin/test" --force --grep foo
  grep -qx "ran b with: --grep foo" "${LAST_LOG}" || die "bin/test --force with an option's value skipped app b"
  assert_eq "$(row_of a "$(summary)")" "PASS" "app a under bin/test --force with an option's value"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/b/test/run"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/bad.sh"
  cp "$repo/bad.sh" "$repo/a/bad.sh"
  step=lint
  for form in . ./ "$repo" "$repo/"; do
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
  printf '%s\n' '#!/usr/bin/env bash' "echo \"ran b with: \$*\"" >"$repo/b/test/run"
  expect_ok "$repo/bin/test" b/test/run --grep foo
  grep -qx "ran b with: --grep foo" "${LAST_LOG}" || die "a named app with no root app beside it lost an option's value"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/b/test/run"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "notes"
  git -C "$repo" mv a/notes b/notes
  expect_ok "$repo/bin/test"
  sum="$(summary)"
  assert_eq "$(row_of a "$sum")" "PASS" "the app a rename moved a file out of"
  assert_eq "$(row_of b "$sum")" "PASS" "the app a rename moved a file into"
  for app in root suite all check clean files force jobs; do
    mkdir -p "$repo/$app/test"
    printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$repo/$app/test/run"
    chmod +x "$repo/$app/test/run"
    run_log "$repo/bin/test"
    assert_rc 2 "bin/test beside an app named $app"
    grep -qF "an app folder cannot be named $app" "${LAST_LOG}" || die "an app named $app was not refused"
    run_log "$repo/bin/format" --check
    assert_rc 2 "bin/format --check beside an app named $app"
    rm -r "${repo:?}/$app"
  done
}

test_git_failures() {
  say "a git listing that fails stops the script instead of passing on no files"
  local repo stubs="$WORK/failing-git" real lang
  real="$(command -v git)"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/shell/test" "$repo/ios/Sources/App" "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/shell/test/run"
  chmod +x "$repo/shell/test/run"
  printf '%s\n' '// swift-tools-version: 6.0' 'import PackageDescription' '' 'let package = Package(name: "App")' \
    >"$repo/ios/Package.swift"
  printf 'public func one() -> Int { 1 }\n' >"$repo/ios/Sources/App/One.swift"
  printf '%s\n' '#!/usr/bin/env bash' 'if true;then' 'echo   "loose"' 'fi' >"$repo/loose.sh"
  cat >"$stubs/git" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  case "\$arg" in
    ls-files | diff) exit 128 ;;
  esac
done
exec "$real" "\$@"
EOF
  chmod +x "$stubs/git"
  run_log env PATH="$stubs:$PATH" "$repo/bin/ci" --changed
  assert_rc 1 "bin/ci --changed whose git listing fails"
  grep -qx "bin/ci: git could not list the changed files" "${LAST_LOG}" || die "the dispatcher passed a git listing that failed"
  run_log env PATH="$stubs:$PATH" "$repo/bin/ci" --changed --files
  assert_rc 1 "bin/ci --changed --files whose git listing fails"
  run_log env PATH="$stubs:$PATH" "$repo/bin/_root-format" --check
  assert_rc 128 "the repo-level format whose git listing fails"
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/shell" "$repo/bin/_shell/lint" --all
  assert_rc 128 "shell lint whose git listing fails"
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/shell" "$repo/bin/_shell/format" --check --all
  assert_rc 128 "shell format whose git listing fails"
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/shell" "$repo/bin/_shell/build"
  assert_rc 128 "shell build whose git listing fails"
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/ios" "$repo/bin/_ios/lint" --all
  assert_rc 1 "iOS lint whose git listing fails"
  for lang in typescript svelte javascript python rails rust ios shell; do
    run_log env PATH="$stubs:$PATH" APP_DIR="$repo/shell" "$repo/bin/_$lang/ci" --changed --files
    [ "${LAST_RC}" -ne 0 ] || die "$lang ci --changed --files passed a git listing that failed"
  done
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/shell" "$repo/bin/_shell/lint"
  [ "${LAST_RC}" -ne 0 ] || die "shell lint with no paths passed a git listing that failed"
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/ios" "$repo/bin/_ios/lint"
  [ "${LAST_RC}" -ne 0 ] || die "iOS lint with no paths passed a git listing that failed"
  mkdir -p "$stubs/untracked"
  cat >"$stubs/untracked/git" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  [ "\$arg" != ls-files ] || exit 128
done
exec "$real" "\$@"
EOF
  chmod +x "$stubs/untracked/git"
  for lang in typescript svelte javascript python rails rust ios shell; do
    run_log env PATH="$stubs/untracked:$PATH" APP_DIR="$repo/shell" "$repo/bin/_$lang/ci" --changed --files
    [ "${LAST_RC}" -ne 0 ] || die "$lang ci --changed --files passed an untracked listing that failed"
  done
  run_log env PATH="$stubs/untracked:$PATH" APP_DIR="$repo/shell" "$repo/bin/_shell/lint"
  [ "${LAST_RC}" -ne 0 ] || die "shell lint with no paths passed an untracked listing that failed"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "apps"
  rm "$repo/shell/test/run"
  run_log env PATH="$stubs:$PATH" APP_DIR="$repo/shell" "$repo/bin/_shell/ci" --changed
  [ "${LAST_RC}" -ne 0 ] || die "shell ci --changed on a deletion passed a git listing that failed"
  mkdir -p "$repo/python"
  printf '[project]\nname = "app"\n' >"$repo/python/pyproject.toml"
  run_log env PATH="$stubs:$PATH" FLOW_CHECKED_APP="$(cd "$repo/python" && pwd)" APP_DIR="$repo/python" \
    "$repo/bin/_python/build"
  assert_rc 128 "python build whose git listing fails"
}

test_suite_seal() {
  say "the suite saves the tree it checked, not one its run changed"
  local repo
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/tests"
  cat >"$repo/tests/run" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
chmod +x "$(dirname "$0")/../notes"
EOF
  chmod +x "$repo/tests/run"
  printf 'notes\n' >"$repo/notes"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "suite"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the suite's first run"
  [ -x "$repo/notes" ] || die "the suite did not change notes during its run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "a suite whose run changed a file"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "SKIP" "a suite that changed nothing"
}

test_unborn() {
  say "bin/ci runs on a branch with no commits yet"
  local repo sum
  repo="$WORK/unborn"
  git init -q -b main "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/shell"
  seed_shell "$repo/shell"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "shell on an unborn branch"
  assert_eq "$(row_of suite "$sum")" "PASS" "the suite on an unborn branch"
  passes_of "$repo" | grep -qE '^\./test-[0-9a-f]{64}$' || die "an unborn branch saved no pass"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "SKIP" "shell's second run on an unborn branch"
  assert_eq "$(row_of suite "$sum")" "SKIP" "the suite's second run on an unborn branch"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'if true; then' '  echo "staged"' 'fi' >"$repo/shell/staged.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/shell/test/staged_test.sh"
  chmod +x "$repo/shell/staged.sh" "$repo/shell/test/staged_test.sh"
  git -C "$repo" add -A
  expect_ok "$repo/bin/ci" --changed
  sum="$(summary)"
  assert_eq "$(row_of shell "$sum")" "PASS" "bin/ci --changed on the staged files of an unborn branch"
}

test_suite_missing() {
  say "bin/ci and bin/ci --changed fail a repo with no suite"
  local repo sum
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/shell"
  seed_shell "$repo/shell"
  expect_ok "$repo/bin/format"
  expect_fail "$repo/bin/ci"
  grep -q "root-suite: no executable tests/run" "${LAST_LOG}" || die "bin/ci passed a repo with no tests/run"
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "FAIL" "the suite with no tests/run"
  expect_fail "$repo/bin/ci" --changed
  grep -q "root-suite: no executable tests/run" "${LAST_LOG}" || die "bin/ci --changed passed a repo with no tests/run"
}

test_root_check() {
  say "bin/_root-tests checks/<name> runs that one check"
  local repo soon
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  printf '%s\n' '#!/usr/bin/env bash' "echo suite >\"$repo/suite.ran\"" >"$repo/tests/run"
  mkdir -p "$repo/checks"
  soon="revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)"
  printf '%s\n' '#!/usr/bin/env bash' "$soon" 'echo passing-check-ran' >"$repo/checks/pass"
  printf '%s\n' '#!/usr/bin/env bash' "$soon" 'echo failing-check-ran' 'exit 1' >"$repo/checks/fail"
  chmod +x "$repo/checks/pass" "$repo/checks/fail"
  expect_ok "$repo/bin/_root-tests" checks/pass
  grep -qx "passing-check-ran" "${LAST_LOG}" || die "bin/_root-tests did not run the named check"
  grep -q "failing-check-ran" "${LAST_LOG}" && die "bin/_root-tests ran a check it was not named"
  [ ! -e "$repo/suite.ran" ] || die "bin/_root-tests ran tests/run for one check"
  expect_ok "$repo/bin/test" checks/pass
  grep -qx "passing-check-ran" "${LAST_LOG}" || die "bin/test checks/<name> did not run the named check"
  grep -q "failing-check-ran" "${LAST_LOG}" && die "bin/test checks/<name> ran a check it was not named"
  [ ! -e "$repo/suite.ran" ] || die "bin/test checks/<name> ran tests/run"
  expect_fail "$repo/bin/_root-tests" checks/fail
  grep -qx "failing-check-ran" "${LAST_LOG}" || die "bin/_root-tests passed a failing named check"
  rm "$repo/checks/fail"
  printf '%s\n' '#!/usr/bin/env bash' 'revisit=2099-01-01' >"$repo/checks/far"
  printf '%s\n' '#!/usr/bin/env bash' 'echo undated' >"$repo/checks/undated"
  chmod +x "$repo/checks/far" "$repo/checks/undated"
  expect_fail "$repo/bin/_root-tests" checks/far
  grep -qx "root-suite: checks/far revisits on 2099-01-01, more than 30 days out" "${LAST_LOG}" ||
    die "bin/_root-tests passed a check dated more than 30 days out"
  expect_fail "$repo/bin/_root-tests"
  grep -qx "root-suite: checks/far revisits on 2099-01-01, more than 30 days out" "${LAST_LOG}" ||
    die "bin/ci passed a check dated more than 30 days out"
  grep -qx "root-suite: checks/undated names no revisit=YYYY-MM-DD date" "${LAST_LOG}" ||
    die "bin/ci passed a check with no revisit date"
  [ ! -e "$repo/suite.ran" ] || die "bin/_root-tests ran tests/run past a misdated check"
  rm "$repo/checks/far" "$repo/checks/undated"
  printf '%s\n' '#!/usr/bin/env bash' 'revisit=2026-01-01' 'exit 1' >"$repo/checks/stale"
  expect_fail "$repo/bin/_root-tests"
  grep -qx "root-suite: checks/stale is not executable, so it never runs" "${LAST_LOG}" ||
    die "bin/_root-tests passed a check that is not executable"
  [ ! -e "$repo/suite.ran" ] || die "bin/_root-tests ran tests/run past a check that is not executable"
  chmod +x "$repo/checks/stale"
  mkdir -p "$repo/a/test"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/a/test/run"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_shell/ci"
  chmod +x "$repo/a/test/run" "$repo/bin/_shell/ci"
  expect_fail "$repo/bin/ci" a
  grep -qx "root-suite: checks/stale failed" "${LAST_LOG}" || die "bin/ci <app> skipped the pin checks"
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "bin/ci <app> with an expired pin check"
  assert_eq "$(row_of a "$(summary)")" "PASS" "the app bin/ci <app> names"
  [ ! -e "$repo/suite.ran" ] || die "bin/ci <app> ran tests/run for the pin checks"
  expect_ok "$repo/bin/ci" --clean a
  grep -q "checks/stale" "${LAST_LOG}" && die "bin/ci --clean <app> ran the pin checks"
  rm "$repo/checks/stale"
  expect_ok "$repo/bin/ci" a
  grep -qx "passing-check-ran" "${LAST_LOG}" || die "bin/ci <app> did not run a passing pin check"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "bin/ci <app> with passing pin checks"
  [ ! -e "$repo/suite.ran" ] || die "bin/ci <app> ran tests/run for the pin checks"
  return 0
}

test_steps() {
  say "bin/ci runs an app's four steps at once"
  local repo lang app serial="" stubs="$WORK/steps-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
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

test_jobs() {
  mac_only test_jobs || return 0
  say "the dispatcher caps how many apps run at once"
  local repo cap
  jobs_repo
  expect_ok "$repo/bin/build" --jobs 2
  assert_eq "$(most_at_once)" 2 "the most apps --jobs 2 ran at once"
  grep -q -- "--jobs" "$RUNNING.args" && die "the dispatcher passed --jobs to an app"
  cap=$(($(getconf _NPROCESSORS_ONLN) / 2))
  [ "$cap" -ge 1 ] || cap=1
  [ "$cap" -le 4 ] || cap=4
  : >"$RUNNING.counts"
  expect_ok untuned "$repo/bin/build"
  [ "$(most_at_once)" -le "$cap" ] || die "ran more than $cap apps at once"
  expect_fail "$repo/bin/build" --jobs 0
  grep -q "takes a whole number of at least 1" "${LAST_LOG}" || die "--jobs 0 was accepted"
  run_log script -q /dev/null "$repo/bin/build" --jobs 2
  grep -q "bin/build: [0-9]/5 apps done, 0m0[0-9]s" "${LAST_LOG}" || die "the dispatcher showed no progress on a terminal"
  unset RUNNING
}

test_interrupt() {
  say "Ctrl-C stops every process the dispatcher started"
  local repo name home sig
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  for name in a b; do
    mkdir -p "$repo/$name/test"
    printf '%s\n' '#!/usr/bin/env bash' >"$repo/$name/test/run"
    chmod +x "$repo/$name/test/run"
  done
  slow_to_stop "$repo/bin/_shell/build"
  mkdir "$repo/tests"
  slow_to_stop "$repo/tests/run"
  home="$(tmp_home "$repo")"
  for sig in INT HUP; do
    stopped_clean "bin/ci" "$sig" "$home" 9 "$repo/bin/ci" --jobs 2 --force
  done
  slow_git_interrupt "$repo" "diff -z" lint "while listing the changed files"
  slow_git_interrupt "$repo" "add -u" ci "while hashing an app's tree"
}

slow_git_interrupt() {
  local repo="$1" on="$2" phase="$3" when="$4" stubs="$WORK/slow-git" home pid rc=0 tries=0
  home="$(tmp_home "$repo")"
  litter "${home%/*}"
  mkdir -p "$stubs"
  cat >"$stubs/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
  *" $on "*)
    : >"$WORK/slow-$phase"
    exec sleep 60
    ;;
esac
exec "$(command -v git)" "\$@"
EOF
  chmod +x "$stubs/git"
  "${ALONE[@]}" PATH="$stubs:$PATH" \
    perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV" "$repo/bin/$phase" >/dev/null 2>&1 &
  pid=$!
  until [ -f "$WORK/slow-$phase" ]; do
    kill -0 "$pid" 2>/dev/null || die "bin/$phase exited before git was slow $when"
    tries=$((tries + 1))
    [ "$tries" -le 600 ] || die "bin/$phase never reached the slow git $when"
    sleep 0.1
  done
  kill -INT -- "-$pid"
  wait "$pid" || rc=$?
  [ "$rc" -ne 0 ] || die "bin/$phase passed when interrupted $when"
  [ ! -e "${home%/*}" ] || die "Ctrl-C $when left temp files: $(left_in "${home%/*}")"
}

test_ci_time() {
  mac_only test_ci_time || return 0
  say "bin/ci records each app's time and fails a slower run"
  local repo host limits file sum row limit took want name id
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  [ -n "$host" ] || die "this machine gave bin/_ci-timeout no id"
  limits="$WORK/limits"
  run_log env PATH="$(dirname "$(command -v bash)"):/usr/bin:/bin" "$BIN_STUBS/bin/_ci-timeout" --machine
  assert_eq "$(cat "${LAST_LOG}")" "$host" "this machine's id with /usr/sbin off PATH"
  for row in "100 125 1" "100 120 0" "10 15 1" "1 5 0"; do
    read -r limit took want <<<"$row"
    printf '000000000000 1 1\n%s 1 %s\n' "$host" "$limit" >"$limits"
    run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" "$took" 1
    assert_rc "$want" "a ${took}s run against a ${limit}s line"
    [ "$want" = 0 ] || grep -qx "$host 1 $limit" "$limits" || die "a ${took}s run that failed rewrote its ${limit}s line"
  done
  grep -qx "$host 1 5" "$limits" || die "a passing run did not record its time"
  grep -qx "000000000000 1 1" "$limits" || die "a passing run changed another machine's line"
  printf 'Old-Hostname 1 40\n%s 1 10\n' "$host" >"$limits"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 12 1
  assert_eq "$(cat "$limits")" "$host 1 12" "a line keyed on a hostname after a pass"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 3 1
  assert_eq "$(cat "$limits")" "$host 1 12" "a time line after a faster pass"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 14 1
  assert_eq "$(cat "$limits")" "$host 1 14" "a time line after a faster pass and then an ordinary one"
  printf '%s 1 10\n' "$host" >"$limits"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 30 3
  grep -qx "$host 3 30" "$limits" || die "a run beside two other apps did not record its own time"
  grep -qx "$host 1 10" "$limits" || die "a run beside two other apps changed the time recorded alone"
  run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" 30 1
  assert_rc 1 "a slower run alone, beside a time recorded under more load"
  run_log "$BIN_STUBS/bin/_ci-timeout" --limit "$limits"
  assert_eq "$(cat "${LAST_LOG}")" "30" "the bound bin/commit takes from a machine's lines"
  printf '%s 3 100\n%s 1 30\n' "$host" "$host" >"$WORK/limits-first"
  run_log "$BIN_STUBS/bin/_ci-timeout" --limit "$WORK/limits-first"
  assert_eq "$(cat "${LAST_LOG}")" "100" "the bound bin/commit takes when the largest line comes first"
  printf '%s 40\n' "$host" >"$limits"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 50 1
  assert_eq "$(cat "$limits")" "$host 1 50" "a line with no apps-at-once count after a pass"
  for row in "$host 1 ten" "$host 1 1.5"; do
    printf '%s\n' "$row" >"$limits"
    run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" 5 1
    assert_rc 2 "a line with no whole number of seconds: $row"
    grep -q "is not a whole number of seconds" "${LAST_LOG}" || die "a line with no seconds was not named: $row"
  done
  for took in 1.5 5s; do
    run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" "$took" 1
    assert_rc 2 "a run time that is not a whole number: $took"
    grep -qxF "bin/_ci-timeout: seconds and apps run at once must be whole numbers, got '$took'" "${LAST_LOG}" ||
      die "a run time that is not a whole number was not named: $took"
  done
  run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" 5 1.5
  assert_rc 2 "a load that is not a whole number"
  grep -qxF "bin/_ci-timeout: seconds and apps run at once must be whole numbers, got '1.5'" "${LAST_LOG}" ||
    die "a load that is not a whole number was not named"
  for row in "box AAAA" "box-2 AAAA" "box-2 BBBB" "box NONE"; do
    read -r name id <<<"$row"
    mkdir -p "$WORK/machine-$name-$id"
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$WORK/machine-$name-$id/hostname"
    if [ "$id" = NONE ]; then
      printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$WORK/machine-$name-$id/ioreg"
    else
      printf '%s\n' '#!/usr/bin/env bash' \
        "printf '%s\n' '<?xml version=\"1.0\" encoding=\"UTF-8\"?>' '<plist version=\"1.0\"><array><dict><key>IOPlatformUUID</key><string>$id</string></dict></array></plist>'" \
        >"$WORK/machine-$name-$id/ioreg"
    fi
    chmod +x "$WORK/machine-$name-$id/hostname" "$WORK/machine-$name-$id/ioreg"
  done
  : >"$limits"
  expect_ok env PATH="$WORK/machine-box-AAAA:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 5 1
  expect_ok env PATH="$WORK/machine-box-2-AAAA:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 7 1
  assert_eq "$(wc -l <"$limits" | tr -d ' ')" "1" "one machine whose hostname gained a -2 suffix"
  expect_ok env PATH="$WORK/machine-box-2-BBBB:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 30 1
  assert_eq "$(wc -l <"$limits" | tr -d ' ')" "2" "two machines whose hostnames differ only by -2"
  grep -q " 1 30$" "$limits" || die "a second machine's run was not recorded on its own line"
  grep -qF "$host" "$limits" && die "a stubbed machine id matched this machine's"
  cp "$limits" "$WORK/limits-before"
  run_log env PATH="$WORK/machine-box-NONE:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 500 1
  assert_rc 0 "a machine with no id"
  grep -q "neither judged nor recorded" "${LAST_LOG}" || die "a machine with no id did not say its time was left alone"
  cmp -s "$limits" "$WORK/limits-before" || die "a machine with no id changed the time file"
  run_log env PATH="$WORK/machine-box-NONE:$PATH" "$BIN_STUBS/bin/_ci-timeout" --limit "$limits"
  assert_eq "$(cat "${LAST_LOG}")" "" "the bound bin/commit takes on a machine with no id"
  repo="$(new_repo)"
  printf '%s 1 10\n' "$host" >"$repo/.ci-timeout"
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$repo/.ci-timeout" 3 1
  grep -qx "$host 1 10" "$repo/.ci-timeout" || die "a pass on main rewrote its time line"

  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/python"
  seed_python "$repo/python"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "app"
  git -C "$repo" switch -q -c work
  expect_ok "$repo/bin/ci" python
  file="$repo/python/.ci-timeout"
  grep -qE "^$host alone [0-9]+$" "$file" || die "a full pass did not record the app's time with what ran beside it"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "SKIP" "a new time file left python unchanged"
  mkdir -p "$repo/shell/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/shell/test/run"
  chmod +x "$repo/shell/test/run"
  expect_ok "$repo/bin/ci"
  printf '# Notes\n' >"$repo/python/notes.md"
  expect_ok "$repo/bin/ci" python shell --jobs 2
  grep -qE "^bin/ci: python took [0-9]+s \(limit [0-9]+ for $host when it runs alone\)$" "${LAST_LOG}" ||
    die "a run whose sibling skipped was not timed as one that ran alone"
  assert_eq "$(row_of shell "$(summary)")" "SKIP" "a sibling app nothing changed"
  grep -q " shell" "$file" && die "a run whose sibling skipped was recorded as beside it"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$repo/bin/_ci-timeout"
  expect_fail "$repo/bin/ci" --force
  sum="$(summary)"
  assert_eq "$(row_of python "$sum")" "FAIL" "a slower run"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of python "$(summary)")" "FAIL" "the run after a slower one, which kept no sentinel to skip on"

  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  git -C "$repo" symbolic-ref HEAD refs/heads/work
  for name in slow fast; do
    mkdir -p "$repo/$name/test"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/$name/test/run"
    chmod +x "$repo/$name/test/run"
  done
  expect_ok "$repo/bin/ci" slow fast --jobs 2
  grep -qE "^$host fast [0-9]+$" "$repo/slow/.ci-timeout" || die "slow ran beside fast but was not recorded as beside it"
  grep -qE "^$host slow [0-9]+$" "$repo/fast/.ci-timeout" || die "fast ran beside slow but was not recorded as beside it"
  printf 'true\n' >>"$repo/slow/test/run"
  printf 'false\n' >>"$repo/fast/test/run"
  cp "$repo/slow/.ci-timeout" "$WORK/slow-times"
  expect_fail "$repo/bin/ci" slow fast --jobs 2
  assert_eq "$(row_of slow "$(summary)")" "PASS" "an app whose sibling failed"
  grep -qE "^bin/ci: slow took [0-9]+s, not timed: something beside it did not run in full$" "${LAST_LOG}" ||
    die "an app whose sibling failed was timed"
  cmp -s "$repo/slow/.ci-timeout" "$WORK/slow-times" || die "an app whose sibling failed had its time recorded"
}

test_root_app() {
  say "root app excludes sibling folders"
  local repo saved sum
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  seed_python "$repo"
  mkdir -p "$repo/ios/Sources/App"
  : >"$repo/ios/Package.swift"
  echo "public func other() {}" >"$repo/ios/Sources/App/Other.swift"
  expect_ok "$repo/bin/_python/dependencies"
  expect_ok "$repo/bin/_python/format" --all
  expect_ok "$repo/bin/_python/ci"
  saved="$(passes_of "$repo")"
  echo "public func more() {}" >>"$repo/ios/Sources/App/Other.swift"
  expect_ok "$repo/bin/_python/ci"
  grep -q "sentinel written" "${LAST_LOG}" && die "sibling ios edit rewrote the root sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "root hash changed"
  mkdir -p "$repo/.claude" "$repo/checks"
  printf '# Notes\n' >"$repo/README.md"
  printf '# Repo\n' >"$repo/CLAUDE.md"
  printf '# Rule\n' >"$repo/.claude/rule.md"
  printf '# Pins\n' >"$repo/checks/README.md"
  expect_ok "$repo/bin/_python/ci"
  grep -q "sentinel written" "${LAST_LOG}" && die "a corpus edit rewrote the root sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "the root hash after a corpus edit"
  printf 'def pin() -> int:\n    return 1\n' >"$repo/checks/pin.py"
  expect_ok "$repo/bin/_python/ci"
  grep -q "sentinel written" "${LAST_LOG}" || die "the root app kept its pass after a check it lints changed"
  printf '\n\ndef test_add_zero() -> None:\n    assert add(0, 0) == 0\n' >>"$repo/tests/test_add.py"
  expect_ok "$repo/bin/_python/ci"
  grep -q "sentinel written" "${LAST_LOG}" || die "the root app kept its pass after its own test changed"
  run_log "$repo/bin/_dispatch" bogus
  assert_rc 2 "an unknown phase"
  grep -qx "bin/_dispatch: unknown phase: bogus" "${LAST_LOG}" || die "the dispatcher ran an unknown phase"
  expect_ok "$repo/bin/ci" --root --force
  sum="$(summary)"
  assert_eq "$(row_of root "$sum")" "PASS" "--root runs the root app"
  assert_eq "$(row_of ios "$sum")" "SKIP" "--root leaves the sibling app"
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
    printf '%s\n' '#!/usr/bin/env bash' "echo \"LEAF $phase args=[\$*]\"" >"$repo/bin/_python/$phase"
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
  for path in tests tests/ ./tests "$repo/tests"; do
    expect_ok "$repo/bin/test" "$path"
    assert_eq "$(row_of root "$(summary)")" "PASS" "the root app given its folder $path to test"
    grep -qxF "LEAF test args=[tests]" "${LAST_LOG}" || die "bin/test $path did not hand the root app its tests folder"
    expect_ok "$repo/bin/format" "$path"
    assert_eq "$(row_of root "$(summary)")" "PASS" "the root app given its folder $path to format"
  done
  expect_ok "$repo/bin/ci" --changed --root --files
  grep -qx "tests/x.sh" "${LAST_LOG}" || die "bin/ci --changed --root --files left out the root app's tests folder"
  grep -qx "docs/x.md" "${LAST_LOG}" || die "bin/ci --changed --root --files left out the root app's own file"
  expect_ok "$repo/bin/ci" --changed --suite --files
  grep -qx "tests/x.sh" "${LAST_LOG}" || die "bin/ci --changed --suite --files left out the tests folder"
  grep -qx "docs/x.md" "${LAST_LOG}" && die "bin/ci --changed --suite --files listed a root app's own file"
  mkdir -p "$repo/.claude"
  printf '{}\n' >"$repo/.claude/settings.json"
  expect_ok "$repo/bin/format" .claude/settings.json
  grep -qxF "LEAF format args=[.claude/settings.json]" "${LAST_LOG}" || die "bin/format kept a root app from the agent settings it formats"
  expect_ok "$repo/bin/ci" --changed --root --files
  grep -qx ".claude/settings.json" "${LAST_LOG}" || die "bin/ci --changed --root --files left out the agent settings"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "settled"
  printf '{ }\n' >"$repo/.claude/settings.json"
  expect_ok "$repo/bin/test"
  assert_eq "$(row_of root "$(summary)")" "PASS" "the root app after only the agent settings changed"
  printf '{}\n' >"$repo/.claude/settings.json"
  printf '# Rule\n' >"$repo/.claude/rule.md"
  expect_ok "$repo/bin/test"
  assert_eq "$(row_of root "$(summary)")" "SKIP" "the root app after only a rule changed"
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' "revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)" >"$repo/checks/pass"
  chmod +x "$repo/checks/pass"
  printf '# Repo\n' >"$repo/CLAUDE.md"
  expect_ok "$repo/bin/test" checks/pass tests/x.sh
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the repo suite given a check beside a root app's path"
  grep -qxF "LEAF test args=[tests/x.sh]" "${LAST_LOG}" || die "bin/test handed the root app a check meant for the suite"
  expect_ok "$repo/bin/format" CLAUDE.md tests/x.sh
  grep -qxF "LEAF format args=[tests/x.sh]" "${LAST_LOG}" || die "bin/format handed the root app a file meant for the suite"
  mkdir -p "$repo/web"
  printf '{}\n' >"$repo/web/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  printf '%s\n' '#!/usr/bin/env bash' "echo \"WEB test args=[\$*]\"" >"$repo/bin/_typescript/test"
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
  printf '%s\n' '#!/usr/bin/env bash' "echo \"API test args=[\$*]\"" >"$repo/bin/_rails/test"
  printf 'def test_a() -> None:\n    pass\n' >"$repo/tests/test_a.py"
  for path in -s -vs; do
    expect_ok "$repo/bin/test" "$path" tests/test_a.py
    grep -qxF "LEAF test args=[$path tests/test_a.py]" "${LAST_LOG}" ||
      die "bin/test read the path after $path as a value its owner's language gives the option none"
    grep -q "API test" "${LAST_LOG}" && die "bin/test sent a root app's path after $path to a Rails app"
  done
  expect_ok "$repo/bin/test" --color api/config/application.rb
  grep -qF "API test args=[--color config/application.rb]" "${LAST_LOG}" ||
    die "bin/test read a Rails path after --color as pytest's value"
  mkdir -p "$repo/src"
  expect_ok "$repo/bin/test" --web --dir src
  grep -qxF "WEB test args=[--dir src]" "${LAST_LOG}" || die "bin/test read a bare word after --dir as the root app's path"
  return 0
}

test_app_language() {
  say "the dispatcher tells each app's language by its manifest"
  local spec dir file parts files
  # shellcheck source=../../bin/lib/apps.sh
  . "$BIN_STUBS/bin/lib/apps.sh"
  for spec in "rails Gemfile" "rust Cargo.toml" "ios Package.swift" "ios App.xcodeproj" "python pyproject.toml" \
    "typescript package.json tsconfig.json" "javascript package.json" "shell test/run" \
    "ios App.xcodeproj Gemfile" "ios Package.swift Gemfile" "ios App.xcworkspace Gemfile" \
    "typescript package.json tsconfig.json Gemfile" "javascript package.json Gemfile" \
    "rails package.json Gemfile config/application.rb" "python pyproject.toml Gemfile" "rust Cargo.toml Gemfile" \
    "rails package.json Gemfile test/dummy/config/application.rb"; do
    read -r -a parts <<<"$spec"
    files=("${parts[@]:1}")
    dir="$(mktemp -d "$WORK/app.XXXXXX")"
    for file in "${files[@]}"; do
      case "$file" in
        *.xcodeproj | *.xcworkspace) mkdir -p "$dir/$file" ;;
        test/run)
          mkdir -p "$dir/test"
          printf '#!/usr/bin/env bash\n' >"$dir/test/run"
          chmod +x "$dir/test/run"
          ;;
        */*)
          mkdir -p "$dir/${file%/*}"
          : >"$dir/$file"
          ;;
        *) : >"$dir/$file" ;;
      esac
    done
    is_app_dir "$dir" || die "a folder with ${files[*]} is not an app"
    assert_eq "$(app_language "$dir")" "${parts[0]}" "the language of a folder with ${files[*]}"
  done
  svelte_apps
  dir="$(mktemp -d "$WORK/app.XXXXXX")"
  is_app_dir "$dir" && die "an empty folder counts as an app"
  app_language "$dir" && die "an empty folder has a language"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  printf '%s\n' '[package]' 'name = "root"' '' '[workspace]' 'members = [' '  "core",' "  'tools/*'," '  "c*",' ']' \
    'exclude = ["cli"]' >"$dir/Cargo.toml"
  for file in core cli other; do
    mkdir -p "$dir/$file"
    printf '[package]\nname = "%s"\n' "$file" >"$dir/$file/Cargo.toml"
  done
  is_app_dir "$dir/core" && die "a member of the root's Cargo workspace counts as its own app"
  app_language "$dir/core" && die "a member of the root's Cargo workspace has its own language"
  is_app_dir "$dir/cli/" || die "a crate the root's workspace excludes is not an app"
  is_app_dir "$dir/other" || die "a crate outside the root's workspace is not an app"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  printf '%s\n' '[package]' 'name = "root"' '' '[dependencies]' 'inline = { path = "inline" }' '' \
    '[dependencies.tabled]' 'path = "./tabled/"' '' '[workspace]' 'exclude = ["shut"]' >"$dir/Cargo.toml"
  for file in inline tabled deep shut other; do
    mkdir -p "$dir/$file"
    printf '[package]\nname = "%s"\n' "$file" >"$dir/$file/Cargo.toml"
  done
  printf '\n[dev-dependencies]\ndeep = { path = "../deep" }\nshut = { path = "../shut" }\n' >>"$dir/tabled/Cargo.toml"
  for file in inline tabled deep; do
    is_app_dir "$dir/$file" && die "a path dependency of the root's workspace counts as its own app: $file"
  done
  is_app_dir "$dir/shut" || die "a path dependency the root's workspace excludes is not an app"
  is_app_dir "$dir/other" || die "a crate nothing in the root's workspace names is not an app"
  dir="$(mktemp -d "$WORK/work space [1] {a,b} *.XXXXXX")"
  printf '%s\n' '[workspace]' 'members = ["mem bers/*"]' >"$dir/Cargo.toml"
  for file in "mem bers/m1" dep; do
    mkdir -p "$dir/$file"
    printf '[package]\nname = "%s"\n' "${file##*/}" >"$dir/$file/Cargo.toml"
  done
  printf '\n[dependencies]\ndep = { path = "../../dep" }\n' >>"$dir/mem bers/m1/Cargo.toml"
  is_app_dir "$dir/dep" && die "a path dependency of a workspace member counts as its own app under a path with spaces"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  printf '%s\n' '[workspace]' 'members = ["app"]' '' '[workspace.dependencies]' 'dotted.path = "dotted"' \
    'inline = { path = "inline" }' 'unused = { path = "unused" }' 'quoted = { "path" = "quoted" }' '' \
    '[workspace.dependencies.tabled]' 'path = "tabled"' >"$dir/Cargo.toml"
  for file in app dotted inline tabled unused quoted; do
    mkdir -p "$dir/$file"
    printf '[package]\nname = "%s"\n' "$file" >"$dir/$file/Cargo.toml"
  done
  printf '%s\n' '' '[dependencies]' 'dotted.workspace = true' 'quoted.workspace = true' '' '[target.x.dev-dependencies]' \
    'inline = { workspace = true }' '' '[build-dependencies.tabled]' 'workspace = true' >>"$dir/app/Cargo.toml"
  for file in dotted inline tabled quoted; do
    is_app_dir "$dir/$file" && die "a path dependency a workspace member inherits counts as its own app: $file"
  done
  is_app_dir "$dir/unused" || die "a workspace dependency no member inherits is not an app"
  return 0
}

test_die_fixture() {
  say "a failed test keeps its fixture"
  local script="$WORK/dies" kept
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/harness.sh\"" 'start_work' "repo=\"\$(new_repo)\"" \
    "keep \"\$repo\"" "echo kept >\"\$repo/marker\"" 'die "on purpose"' >"$script"
  chmod +x "$script"
  run_log "$script"
  assert_rc 1 "a test that dies"
  kept="$(sed -n 's/^fixture: //p' "${LAST_LOG}")"
  [ -n "$kept" ] && [ -f "$kept/marker" ] || die "a failed test's fixture was gone: $kept"
  litter "${kept%/*}"
  [[ "$kept" == "$BIN_TMP_HOME"/kept/fixture.??????/repo.* ]] || die "a failed test's fixture was kept outside $BIN_TMP_HOME/kept: $kept"
}

test_helper_failure() {
  say "a helper that fails inside a command substitution stops the test"
  local script="$WORK/helper"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/harness.sh\"" 'start_work' \
    'helper() { false; echo partial; }' "got=\"\$(helper)\"" "echo \"reached \$got\"" >"$script"
  chmod +x "$script"
  run_log "$script"
  assert_rc 1 "a test whose helper failed"
  ! grep -q "reached" "${LAST_LOG}" || die "a test ran on past a helper that failed"
}

test_runs_in_work() {
  say "each test runs inside its own work folder"
  assert_eq "$(pwd -P)" "$(cd "$WORK" && pwd -P)" "the folder a test runs in"
}

test_fingerprint() {
  say "an app's fingerprint covers every file its steps read"
  local repo app
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  grep -vx 'vendor/' "$repo/.gitignore" >"$WORK/fingerprint.gitignore"
  cat "$WORK/fingerprint.gitignore" >"$repo/.gitignore"
  mkdir -p "$repo/sh/test" "$repo/sh/vendor"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/sh/test/run"
  chmod +x "$repo/sh/test/run"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "shell app"
  expect_ok "$repo/bin/ci"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/sh/vendor/loose.sh"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "FAIL" "an untracked vendor/ script's app"
  rm "$repo/sh/vendor/loose.sh"
  printf '.DS_Store\n' >>"$repo/.gitignore"
  git -C "$repo" commit -q -am "ignore finder files"
  expect_ok "$repo/bin/ci"
  : >"$repo/bin/lib/.DS_Store"
  : >"$repo/bin/_shell/.DS_Store"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "SKIP" "an app after an ignored file landed in bin/"
  grep -qE '^  sh +: SKIP \(' "${LAST_LOG}" || die "an ignored file in bin/ reran an app"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'name=a' "echo \"\$name\"" >"$repo/sh/name.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/sh/test/name_test.sh"
  chmod +x "$repo/sh/name.sh" "$repo/sh/test/name_test.sh"
  expect_ok "$repo/bin/ci"
  printf 'enable=require-variable-braces\n' >"$repo/.shellcheckrc"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "FAIL" "an app after its parent folder's .shellcheckrc changed"
  rm "$repo/.shellcheckrc"
  expect_ok "$repo/bin/ci"
  printf 'notes\n' >"$repo/README.md"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "SKIP" "an app after its parent folder's README changed"
  printf 'enable=require-variable-braces\n' >"$WORK/.shellcheckrc"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "FAIL" "an app after a .shellcheckrc above the repo changed"
  rm "$WORK/.shellcheckrc"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "name"
  git -C "$repo" worktree add -q "$WORK/away/wt"
  app="$WORK/away/wt"
  expect_ok "$app/bin/ci"
  expect_ok "$app/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "SKIP" "a second run in $app"
  printf 'enable=require-variable-braces\n' >"${app%/*}/.shellcheckrc"
  expect_fail "$app/bin/ci"
  assert_eq "$(row_of sh "$(summary)")" "FAIL" "an app in $app after a .shellcheckrc above it changed"
  local lang before
  for lang in typescript javascript; do
    cat >"$repo/bin/_$lang/hashprobe" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/../lib/tree-sentinel.sh"
tree_hash
EOF
    chmod +x "$repo/bin/_$lang/hashprobe"
    mkdir -p "$repo/$lang"
    printf '{ "name": "app" }\n' >"$repo/$lang/package.json"
  done
  printf '{ "extends": "../config/strict" }\n' >"$repo/typescript/tsconfig.json"
  mkdir -p "$repo/config" "$repo/typescript/node_modules/.bin"
  cat >"$repo/typescript/node_modules/.bin/tsc" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$PWD/tsconfig.json" ${TSC_LISTS:-}
EOF
  chmod +x "$repo/typescript/node_modules/.bin/tsc"
  before="$(cd "$repo/typescript" && ../bin/_typescript/hashprobe)"
  [ "$(cd "$repo/typescript" && ../bin/_typescript/hashprobe)" = "$before" ] ||
    die "a TypeScript app's hash changed with nothing changed"
  printf '%s\n' '{' '  // shared' '  "compilerOptions": { "strict": true },' '}' >"$repo/config/strict.json"
  before="$(cd "$repo/typescript" && ../bin/_typescript/hashprobe)"
  printf '%s\n' '{' '  // shared' '  "compilerOptions": { "strict": false },' '}' >"$repo/config/strict.json"
  [ "$(cd "$repo/typescript" && ../bin/_typescript/hashprobe)" != "$before" ] ||
    die "a TypeScript app's hash missed a change to the tsconfig it extends"
  printf '\357\273\277{ "extends": "../config/strict" }\n' >"$repo/typescript/tsconfig.json"
  before="$(cd "$repo/typescript" && ../bin/_typescript/hashprobe)"
  printf '%s\n' '{' '  "compilerOptions": { "strict": true },' '}' >"$repo/config/strict.json"
  [ "$(cd "$repo/typescript" && ../bin/_typescript/hashprobe)" != "$before" ] ||
    die "a TypeScript app's hash missed the tsconfig a BOM-led tsconfig extends"
  before="$(cd "$repo/javascript" && ../bin/_javascript/hashprobe)"
  printf '{ "include": ["lib/**"] }\n' >"$repo/.nycrc"
  [ "$(cd "$repo/javascript" && ../bin/_javascript/hashprobe)" != "$before" ] ||
    die "a JavaScript app's hash missed a c8 config above it"
  printf '{ "extends": "../config/c8.json" }\n' >"$repo/javascript/.c8rc.json"
  printf '{ "include": ["src/**"] }\n' >"$repo/config/c8.json"
  before="$(cd "$repo/javascript" && ../bin/_javascript/hashprobe)"
  printf '{ "include": ["lib/**"] }\n' >"$repo/config/c8.json"
  [ "$(cd "$repo/javascript" && ../bin/_javascript/hashprobe)" != "$before" ] ||
    die "a JavaScript app's hash missed the config its .c8rc.json extends"
  mkdir -p "$repo/one" "$repo/two"
  printf '{ "name": "twin" }\n' | tee "$repo/one/package.json" >"$repo/two/package.json"
  [ "$(cd "$repo/one" && ../bin/_javascript/hashprobe)" != "$(cd "$repo/two" && ../bin/_javascript/hashprobe)" ] ||
    die "two apps holding the same files got one hash, so one could skip on the other's pass"
  rm -r "$repo/one" "$repo/two"
  outside_inputs_hashed "$repo"
  svelte_inputs_hashed "$repo"
  home_configs_hashed "$repo"
  tool_inputs_hashed "$repo"
}

test_changed_ci_timeout() {
  say "bin/ci --changed never counts an app's .ci-timeout as a change"
  local repo lang
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/sh/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo shell-suite-ran' >"$repo/sh/test/run"
  chmod +x "$repo/sh/test/run"
  printf 'host 1 5\n' >"$repo/sh/.ci-timeout"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "shell app"
  printf 'host 1 6\n' >"$repo/sh/.ci-timeout"
  mkdir -p "$repo/sh/sub"
  printf 'host 1 6\n' >"$repo/sh/sub/.ci-timeout"
  for lang in typescript svelte javascript python rails rust ios shell; do
    run_log env APP_DIR="$repo/sh" "$repo/bin/_$lang/ci" --changed --files
    assert_rc 0 "$lang ci --changed --files with only a .ci-timeout edited"
    [ ! -s "${LAST_LOG}" ] || die "$lang ci --changed --files listed a .ci-timeout"
  done
  expect_ok "$repo/bin/ci" --changed --sh
  grep -q shell-suite-ran "${LAST_LOG}" && die "bin/ci --changed --sh ran the suite for an edited .ci-timeout"
  rm -r "$repo/sh/sub" "$repo/sh/.ci-timeout"
  expect_ok "$repo/bin/ci" --changed --sh
  grep -q shell-suite-ran "${LAST_LOG}" && die "bin/ci --changed --sh ran the suite for a deleted .ci-timeout"
  return 0
}

test_ios_changed_link() {
  say "iOS bin/ci --changed counts a symlinked source as a change"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/ios/Sources/App" "$repo/lib"
  printf 'public let extra = 1\n' >"$repo/lib/Extra.swift"
  ln -s ../../../lib/Extra.swift "$repo/ios/Sources/App/Extra.swift"
  run_log env APP_DIR="$repo/ios" "$repo/bin/_ios/ci" --changed --files
  assert_rc 0 "iOS ci --changed --files with a symlinked source"
  grep -qx "Sources/App/Extra.swift" "${LAST_LOG}" || die "iOS ci --changed --files left out a symlinked source"
}

test_ios_dependencies_restore() {
  say "iOS bin/dependencies puts the resolved pins back when the resolve fails or is stopped"
  local app="$WORK/ios-deps" stubs="$WORK/ios-deps-stubs" resolved state how
  resolved="$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
  state="$app/.build/xcode-packages/workspace-state.json"
  mkdir -p "$(dirname "$resolved")" "$(dirname "$state")" "$stubs"
  cat >"$stubs/xcodebuild" <<'EOF'
#!/usr/bin/env bash
[ -z "${STOP_PARENT:-}" ] || kill -TERM "$PPID"
exit 1
EOF
  chmod +x "$stubs/xcodebuild"
  for how in failed stopped; do
    printf 'pins\n' >"$resolved"
    printf 'state\n' >"$state"
    if [ "$how" = stopped ]; then
      run_log env STOP_PARENT=1 PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_ios/dependencies"
    else
      run_log env PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_ios/dependencies"
    fi
    [ "${LAST_RC}" -ne 0 ] || die "iOS bin/dependencies passed a resolve that $how"
    [ "$(cat "$resolved" 2>/dev/null)" = pins ] && [ "$(cat "$state" 2>/dev/null)" = state ] ||
      die "iOS bin/dependencies lost Package.resolved or workspace-state.json when the resolve $how"
  done
}

test_ios_nested_packages() {
  say "a root iOS app's package check leaves out a nested app's project"
  local repo swiftpm
  repo="$(new_repo)"
  swiftpm="$repo/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm"
  mkdir -p "$swiftpm" "$repo/widget/Widget.xcodeproj" "$repo/.build/xcode-packages"
  : >"$repo/App.xcodeproj/project.pbxproj"
  printf '{ "pins": [], "version": 2 }\n' >"$swiftpm/Package.resolved"
  printf '{ "object": { "dependencies": [] } }\n' >"$repo/.build/xcode-packages/workspace-state.json"
  printf 'repositoryURL = "https://example.com/widgetdep.git";\n' >"$repo/widget/Widget.xcodeproj/project.pbxproj"
  (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo"
  ) || die "a root iOS app's package check read a nested app's project"
  mkdir -p "$repo/App/Sub/Sub.xcodeproj"
  cp "$repo/widget/Widget.xcodeproj/project.pbxproj" "$repo/App/Sub/Sub.xcodeproj/project.pbxproj"
  mv "$repo/App.xcodeproj" "$repo/App/App.xcodeproj"
  if (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo/App"
  ) 2>/dev/null; then
    die "a nested iOS app's package check skipped a project in its own subfolder"
  fi
  repo="$(new_repo)"
  mkdir -p "$repo/App.xcworkspace" "$repo/App/App.xcodeproj" "$repo/Modules/Feature/Feature.xcodeproj"
  for space in App/App.xcodeproj Modules/Feature/Feature.xcodeproj; do
    printf 'isa = XCRemoteSwiftPackageReference;\nrepositoryURL = "https://example.com/appdep.git";\n' \
      >"$repo/$space/project.pbxproj"
  done
  for space in '<FileRef location = "group:App/App.xcodeproj"></FileRef>' \
    '<FileRef location = "container:Modules/Feature/Feature.xcodeproj"></FileRef>' \
    '<Group location = "group:Modules" name = "Modules"><FileRef location = "group:Feature/Feature.xcodeproj"></FileRef></Group>'; do
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version = "1.0">\n%s\n</Workspace>\n' "$space" \
      >"$repo/App.xcworkspace/contents.xcworkspacedata"
    if (
      # shellcheck source=../../bin/_ios/lib/toolchain.sh
      . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
      packages_check "$repo"
    ) 2>/dev/null; then
      die "a root iOS workspace's package check skipped the project its $space names"
    fi
  done
  swiftpm="$repo/App.xcworkspace/xcshareddata/swiftpm"
  mkdir -p "$swiftpm" "$repo/.build/xcode-packages"
  printf '{ "pins": [{ "identity": "appdep", "state": { "revision": "abc" } }], "version": 2 }\n' >"$swiftpm/Package.resolved"
  printf '{ "object": { "dependencies": [{ "packageRef": { "identity": "appdep" }, "state": { "checkoutState": { "revision": "abc" } } }] } }\n' \
    >"$repo/.build/xcode-packages/workspace-state.json"
  (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo"
  ) || die "a root iOS workspace's package check failed projects whose packages are pinned and fetched"
  mkdir -p "$repo/Demo.xcworkspace" "$repo/Examples/Demo/Demo.xcodeproj"
  printf 'isa = XCRemoteSwiftPackageReference;\nrepositoryURL = "https://example.com/demodep.git";\n' \
    >"$repo/Examples/Demo/Demo.xcodeproj/project.pbxproj"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version = "1.0">\n%s\n</Workspace>\n' \
    '<FileRef location = "group:Examples/Demo/Demo.xcodeproj"></FileRef>' >"$repo/Demo.xcworkspace/contents.xcworkspacedata"
  (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo"
  ) || die "a root iOS app's package check held a second workspace's projects to the first one's pins"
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
