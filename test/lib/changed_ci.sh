#!/usr/bin/env bash

changed_ci_mtime() {
  if stat -f %Fm / >/dev/null 2>&1; then
    stat -f %Fm "$1"
  else
    stat -c %.9Y "$1"
  fi
}

formatted_edit() {
  local file
  file="$1/$(source_of "$2")"
  if [ "$2" = "rails" ]; then
    if grep -q "left + right" "$file"; then
      sed 's/left + right/right + left/g' "$file" >"$file.raw"
    else
      sed 's/right + left/left + right/g' "$file" >"$file.raw"
    fi
  elif grep -q "a + b" "$file"; then
    sed 's/a + b/b + a/g' "$file" >"$file.raw"
  else
    sed 's/b + a/a + b/g' "$file" >"$file.raw"
  fi
  cat "$file.raw" >"$file"
  rm "$file.raw"
}

section_changed_ci() {
  local repo app src bin step args_log sent sent_mt step_mt_before step_mt_after step_lines
  committed_app
  src="$(source_of "$lang")"
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci --changed passed unformatted code"
  formatted "$app" "$lang" && die "$lang ci --changed rewrote unformatted code"
  step_lines="$(grep -E '^bin/ci: \[[1-4]/4\] ' "${LAST_LOG}" | awk '{print $2, $3}')"
  assert_eq "$step_lines" "$(printf '%s\n' '[1/4] format' '[2/4] lint' '[3/4] build' '[4/4] test')" \
    "$lang ci --changed step order"
  expect_ok leaf "$app" "$lang" format --all
  expect_ok leaf "$app" "$lang" ci
  sent="$(sentinel_file "$app")"
  [ -f "$sent" ] || die "$lang plain ci wrote no sentinel"
  sent_mt="$(changed_ci_mtime "$sent")"
  step_mt_before="$(changed_ci_mtime "${sent%/*}/ci-format-sentinel")"
  bin="$repo/bin/_$lang"
  args_log="$WORK/step-args-$lang"
  : >"$args_log"
  for step in format lint test; do
    mv "$bin/$step" "$bin/$step.real"
    cat >"$bin/$step" <<EOF
#!/usr/bin/env bash
printf '%s:%s\n' "$step" "\$*" >>"$args_log"
exec "\$(dirname "\$0")/$step.real" "\$@"
EOF
    chmod +x "$bin/$step"
  done
  formatted_edit "$app" "$lang"
  sleep 1
  expect_ok leaf "$app" "$lang" ci --changed
  for step in format lint test; do
    mv "$bin/$step.real" "$bin/$step"
  done
  case "$lang" in
    rust)
      grep -qxF "format:--check --all" "$args_log" || die "$lang ci --changed did not format the whole crate"
      grep -qxF "lint:--all" "$args_log" || die "$lang ci --changed did not lint the whole crate"
      grep -qxF "test:" "$args_log" || die "$lang ci --changed did not test the whole crate"
      ;;
    ios)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:" "$args_log" || die "$lang ci --changed did not test the whole suite"
      ;;
    shell)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:test/add_test.sh" "$args_log" || die "$lang ci --changed did not test only the twin"
      ;;
    typescript | javascript)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:$src" "$args_log" || die "$lang ci --changed did not test only $src"
      ;;
    python)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:tests/test_add.py" "$args_log" || die "$lang ci --changed did not test only the twin"
      ;;
    rails)
      grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
      grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
      grep -qxF "test:test/models/add_test.rb" "$args_log" || die "$lang ci --changed did not test only the twin"
      ;;
  esac
  assert_eq "$(changed_ci_mtime "$sent")" "$sent_mt" \
    "$lang ci --changed touched ci-sentinel"
  step_mt_after="$(changed_ci_mtime "${sent%/*}/ci-format-sentinel")"
  assert_eq "$step_mt_after" "$step_mt_before" "$lang ci --changed touched a step sentinel"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang plain ci skipped after ci --changed"
}

test_dispatch_changed_ci() {
  say "bin/ci --changed runs suite first, then changed app, writes no records, and plain bin/ci runs everything"
  local repo sum order="$WORK/order" suite_sent sh_sent sh_step suite_mt sh_mt sh_step_mt
  dispatch_repo
  cat >"$repo/tests/run" <<EOF
#!/usr/bin/env bash
set -euo pipefail
echo suite >>"$order"
EOF
  chmod +x "$repo/tests/run"
  mv "$repo/bin/_shell/ci" "$repo/bin/_shell/ci.real"
  cat >"$repo/bin/_shell/ci" <<EOF
#!/usr/bin/env bash
echo shell >>"$order"
exec "\$(dirname "\$0")/ci.real" "\$@"
EOF
  chmod +x "$repo/bin/_shell/ci"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "formatted"
  expect_ok "$repo/bin/ci"
  suite_sent="$repo/.flow-states/main/root-suite-sentinel"
  sh_sent="$repo/shell/.flow-states/main/ci-sentinel"
  sh_step="$repo/shell/.flow-states/main/ci-format-sentinel"
  [ -f "$suite_sent" ] && [ -f "$sh_sent" ] && [ -f "$sh_step" ] || die "plain bin/ci did not write its records"
  suite_mt="$(changed_ci_mtime "$suite_sent")"
  sh_mt="$(changed_ci_mtime "$sh_sent")"
  sh_step_mt="$(changed_ci_mtime "$sh_step")"
  formatted_edit "$repo/shell" shell
  sleep 1
  : >"$order"
  expect_ok "$repo/bin/ci" --changed
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "bin/ci --changed suite status"
  assert_eq "$(row_of shell "$sum")" "PASS" "bin/ci --changed changed app status"
  assert_eq "$(row_of python "$sum")" "SKIP" "bin/ci --changed unchanged app status"
  assert_eq "$(tr '\n' ' ' <"$order")" "suite shell " "bin/ci --changed ran suite before changed app"
  assert_eq "$(changed_ci_mtime "$suite_sent")" "$suite_mt" \
    "bin/ci --changed touched root-suite-sentinel"
  assert_eq "$(changed_ci_mtime "$sh_sent")" "$sh_mt" \
    "bin/ci --changed touched ci-sentinel"
  assert_eq "$(changed_ci_mtime "$sh_step")" "$sh_step_mt" \
    "bin/ci --changed touched step sentinel"
  expect_ok "$repo/bin/ci" --changed --files
  assert_eq "$(cat "${LAST_LOG}")" "shell/add" "bin/ci --changed --files"
  expect_ok "$repo/bin/ci"
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "PASS" "plain bin/ci suite after bin/ci --changed"
  assert_eq "$(row_of shell "$sum")" "PASS" "plain bin/ci shell after bin/ci --changed"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "edited"
  expect_ok "$repo/bin/ci" --changed
  grep -q "bin/ci: nothing dirty" "${LAST_LOG}" || die "bin/ci --changed on clean tree missed nothing-dirty line"
}

test_steps_no_record() {
  say "steps_init --no-record never skips a recorded step and writes no step record"
  local dir="$WORK/steps-dir" log="$WORK/steps.log" ran="$WORK/steps.ran"
  mkdir -p "$dir"
  printf 'hash1\n' >"$dir/ci-format-sentinel"
  # shellcheck source=../../bin/lib/steps.sh
  . "$BIN_STUBS/bin/lib/steps.sh"
  : >"$log"
  steps_init "$dir" 0 "hash1" "$log" main '' --no-record
  start_step format bash -c "echo ran >'$ran'"
  start_step lint true
  finish_steps >"$WORK/steps.out"
  [ -f "$ran" ] || die "steps --no-record skipped a step whose sentinel held the hash"
  grep -q "unchanged since it passed" "$WORK/steps.out" && die "steps --no-record reported a skip"
  [ ! -f "$dir/ci-lint-sentinel" ] || die "steps --no-record wrote a step sentinel"
  assert_eq "$(cat "$dir/ci-format-sentinel")" "hash1" "steps --no-record altered existing sentinel"
}

test_root_tests_changed() {
  say "bin/_root-tests --changed runs checks and tests/run without touching root-suite-sentinel"
  local repo sent mt_before
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  mkdir -p "$repo/checks" "$repo/tests"
  cat >"$repo/checks/probe" <<EOF
#!/usr/bin/env bash
revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)
echo check-ran >"$repo/check.ran"
EOF
  cat >"$repo/tests/run" <<EOF
#!/usr/bin/env bash
set -euo pipefail
echo run-ran >"$repo/run.ran"
EOF
  chmod +x "$repo/checks/probe" "$repo/tests/run"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "suite"
  expect_ok "$repo/bin/_root-tests"
  sent="$repo/.flow-states/main/root-suite-sentinel"
  [ -f "$sent" ] || die "bin/_root-tests wrote no sentinel"
  mt_before="$(changed_ci_mtime "$sent")"
  rm -f "$repo/check.ran" "$repo/run.ran"
  sleep 1
  expect_ok "$repo/bin/_root-tests" --changed
  [ -f "$repo/check.ran" ] || die "bin/_root-tests --changed skipped checks/"
  [ -f "$repo/run.ran" ] || die "bin/_root-tests --changed skipped tests/run"
  assert_eq "$(changed_ci_mtime "$sent")" "$mt_before" \
    "bin/_root-tests --changed touched root-suite-sentinel"
}

test_changed_files_helper() {
  say "changed_files lists existing changed and new files, skips excluded folders and nested apps, and deleted_twin_findings uses bin/ci"
  local repo out
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/sub" "$repo/node_modules/pkg" "$repo/.flow-states/main" "$repo/web/src"
  printf 'a\n' >"$repo/keep.txt"
  printf 'b\n' >"$repo/drop.txt"
  printf '{}\n' >"$repo/web/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "init"
  printf 'edited\n' >"$repo/keep.txt"
  rm "$repo/drop.txt"
  printf 'new\n' >"$repo/added.txt"
  printf 'pkg\n' >"$repo/node_modules/pkg/index.js"
  printf 'state\n' >"$repo/.flow-states/main/x"
  printf 'nested\n' >"$repo/web/src/a.ts"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../bin/lib/deletions.sh
    . "$BIN_STUBS/bin/lib/deletions.sh"
    changed_files node_modules
  )"
  assert_eq "$out" "$(printf '%s\n' added.txt keep.txt)" "changed_files filtering"
  mkdir -p "$repo/src" "$repo/tests"
  printf 'x\n' >"$repo/src/a.ts"
  printf 't\n' >"$repo/tests/a.test.ts"
  git -C "$repo" add src tests
  git -C "$repo" commit -q -m "pair"
  rm "$repo/src/a.ts"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../bin/_typescript/lib/sources.sh
    . "$BIN_STUBS/bin/_typescript/lib/sources.sh"
    # shellcheck source=../../bin/lib/deletions.sh
    . "$BIN_STUBS/bin/lib/deletions.sh"
    deleted_twin_findings
  )"
  assert_eq "$out" "bin/ci: no source for test tests/a.test.ts" "deleted_twin_findings prefix for deleted source"
  git -C "$repo" checkout -q -- src/a.ts
  rm "$repo/tests/a.test.ts"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../bin/_typescript/lib/sources.sh
    . "$BIN_STUBS/bin/_typescript/lib/sources.sh"
    # shellcheck source=../../bin/lib/deletions.sh
    . "$BIN_STUBS/bin/lib/deletions.sh"
    deleted_twin_findings
  )"
  assert_eq "$out" "bin/ci: no mirrored test for src/a.ts → tests/a.test.ts" "deleted_twin_findings prefix for deleted twin"
}

removed_changed_findings() {
  local target="$1" root_cmd="bin/""changed" root_helper="bin/_root-""changed" lang path pat
  local names=("$root_cmd" "$root_helper")
  for lang in shell typescript javascript python rails rust ios; do
    names+=("bin/_$lang/""changed")
  done
  pat="$root_cmd|$root_helper|bin/_[a-z*]+/""changed"
  while IFS= read -r -d '' path; do
    [ -f "$target/$path" ] || continue
    for lang in "${names[@]}"; do
      if [ "$path" = "$lang" ]; then
        printf 'removed file present: %s\n' "$path"
      fi
    done
    if grep -qE "$pat" "$target/$path"; then
      printf 'removed command mentioned: %s\n' "$path"
    fi
  done < <(git -C "$target" ls-files -z)
}

test_no_removed_changed_command() {
  say "no tracked file has or mentions the removed changed command"
  local findings scratch bad="bin/""changed"
  findings="$(removed_changed_findings "$BIN_STUBS")"
  assert_eq "$findings" "" "tracked repo files mentioning the removed command"
  scratch="$(new_repo)"
  keep "$scratch"
  printf 'run %s now\n' "$bad" >"$scratch/note.txt"
  git -C "$scratch" add note.txt
  git -C "$scratch" commit -q -m "plant"
  findings="$(removed_changed_findings "$scratch")"
  assert_eq "$findings" "removed command mentioned: note.txt" "planted mention detection"
}
