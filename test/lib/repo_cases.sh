#!/usr/bin/env bash

shell_app() {
  mkdir -p "$1/test"
  printf '%s\n' '#!/usr/bin/env bash' "echo \"ran ${1##*/} with: \$*\"" >"$1/test/run"
  chmod +x "$1/test/run"
}

test_dispatch_named_app() {
  say "bin/dependencies runs the one app it is given, and only bin/ci takes --changed"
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
  expect_ok "$repo/bin/test" b/test/run --grep a/test/run
  mkdir "$repo/test"
  cp "$repo/a/test/run" "$repo/test/run"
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

test_steps_spinner() {
  mac_only test_steps_spinner || return 0
  say "an app's bin/ci shows the step it waits on, on a terminal"
  local repo app
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  export RUNNING="$WORK/spinner-running"
  counting_steps "$repo" shell
  app="$(cd "$repo/shell" && pwd)"
  run_log script -q /dev/null env APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_shell/ci"
  unset RUNNING
  assert_rc 0 "an app's bin/ci on a terminal"
  grep -qF "bin/ci: [1/4] format |" "${LAST_LOG}" || die "bin/ci showed no progress on a terminal"
}

test_repo_tools() {
  mac_only test_repo_tools || return 0
  say "the repo-level format and tests refuse an unknown flag, and the format names a tool that is not installed"
  local repo bin="$WORK/no-tools"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo" shell
  run_log "$repo/bin/_root-format" --al
  assert_rc 2 "the repo-level format given an unknown flag"
  grep -qxF "bin/format: unknown argument: --al" "${LAST_LOG}" || die "the repo-level format did not name the flag it refused"
  run_log "$repo/bin/_root-tests" --al
  assert_rc 2 "the repo-level tests given an unknown flag"
  grep -qxF "root-suite: unknown argument: --al" "${LAST_LOG}" || die "the repo-level tests did not name the flag it refused"
  mkdir -p "$bin"
  ln -s "$(command -v bash)" "$bin/bash"
  printf '# Notes\n' >"$repo/notes.md"
  run_log env PATH="$bin:/usr/bin:/bin" "$repo/bin/_root-format" notes.md
  assert_rc 1 "the repo-level format with no markdownlint-cli2"
  grep -qxF "bin/format: markdownlint-cli2 is not installed (brew install markdownlint-cli2)" "${LAST_LOG}" ||
    die "the repo-level format did not say markdownlint-cli2 is missing"
  run_log env PATH="$bin:/usr/bin:/bin" "$repo/bin/_root-format"
  assert_rc 1 "the repo-level format with no shfmt"
  grep -qxF "bin/format: shfmt is not installed (brew install shfmt)" "${LAST_LOG}" ||
    die "the repo-level format did not say shfmt is missing"
}

test_python_finder() {
  say "the Python scan uses python3 when uv is not installed, and says so when uv finds no Python"
  local dir="$WORK/finder" python
  python="$(command -v python3)"
  mkdir -p "$dir/plain" "$dir/uv" "$dir/app"
  ln -s "$python" "$dir/plain/python3"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$dir/uv/uv"
  chmod +x "$dir/uv/uv"
  printf 'def broken(:\n' >"$dir/app/a.py"
  LAST_LOG="$WORK/finder.log"
  (
    cd "$dir/app" || exit
    # shellcheck source=../../tests/lib/python.sh
    . "$BIN_STUBS/tests/lib/python.sh"
    PATH="$dir/plain" python_marks . a.py
  ) >"${LAST_LOG}" 2>&1
  grep -q "^error a.py:1: Python .* cannot parse it" "${LAST_LOG}" || die "the scan did not run on python3: $(cat "${LAST_LOG}")"
  (
    cd "$dir/app" || exit
    # shellcheck source=../../tests/lib/python.sh
    . "$BIN_STUBS/tests/lib/python.sh"
    PATH="$dir/uv:$PATH" python_marks . a.py
  ) >"${LAST_LOG}" 2>&1
  assert_eq "$(cat "${LAST_LOG}")" "error uv python find found no Python; install one with: uv python install" "a scan with no Python"
}

test_guards_leave_eslint() {
  say "guards leave a TypeScript app's comments to its ESLint run and read every other script's"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" typescript javascript
  mkdir -p "$repo/web/src" "$repo/tool/src"
  printf '{ "name": "web" }\n' | tee "$repo/web/package.json" >"$repo/tool/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  printf '// a note\nexport const one = 1;\n' | tee "$repo/web/src/a.ts" >"$repo/tool/src/a.js"
  expect_fail "$repo/tests/guards"
  grep -q "tool/src/a.js:1: a comment" "${LAST_LOG}" || die "the guards passed a comment in a JavaScript app"
  ! grep -q "web/src/a.ts:1: a comment" "${LAST_LOG}" || die "the guards read a file the app's own lint reads"
}
