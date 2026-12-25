#!/usr/bin/env bash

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
  local repo app src bin step args_log saved step_lines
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
  saved="$(passes_of "$repo")"
  [ -n "$saved" ] || die "$lang plain ci wrote no sentinel"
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
    typescript | javascript | svelte)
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
  assert_eq "$(passes_of "$repo")" "$saved" "$lang ci --changed wrote a sentinel"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang plain ci skipped after ci --changed"
}

test_dispatch_changed_ci() {
  say "bin/ci --changed runs the suite and the changed app, writes no records, and plain bin/ci runs everything"
  local repo sum order="$WORK/order" saved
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
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "edited"
  expect_ok "$repo/bin/ci" --changed
  grep -q "bin/ci: nothing dirty" "${LAST_LOG}" || die "bin/ci --changed on clean tree missed nothing-dirty line"
}

test_steps_no_record() {
  say "steps_init --no-record never skips a recorded step and writes no step record"
  local repo log="$WORK/steps.log" ran="$WORK/steps.ran"
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/.git/ci-passes"
  : >"$repo/.git/ci-passes/format-hash1"
  cd "$repo" || return
  # shellcheck source=../../bin/lib/passes.sh
  . "$BIN_STUBS/bin/lib/passes.sh"
  # shellcheck source=../../bin/lib/steps.sh
  . "$BIN_STUBS/bin/lib/steps.sh"
  : >"$log"
  eval 'tree_hash() { echo hash1; }'
  steps_init 0 "hash1" "$log" main '' --no-record
  start_step format bash -c "echo ran >'$ran'"
  start_step lint true
  finish_steps >"$WORK/steps.out"
  [ -f "$ran" ] || die "steps --no-record skipped a step whose sentinel held the hash"
  grep -q "unchanged since it passed" "$WORK/steps.out" && die "steps --no-record reported a skip"
  assert_eq "$(passes_of "$repo")" "./format-hash1" "the sentinels after steps --no-record"
  steps_init 0 "hash1" "$log" main ''
  start_step format bash -c "echo again >'$ran'"
  start_step lint true
  finish_steps >"$WORK/steps.out"
  assert_eq "$(cat "$ran")" "ran" "a step whose sentinel is in the store"
  grep -qF "[1/2] format ✓ (unchanged since it passed)" "$WORK/steps.out" || die "steps did not report the step it skipped"
  assert_eq "$(passes_of "$repo")" "$(printf '%s\n' ./format-hash1 ./lint-hash1)" "the sentinels after a recorded run"
}

test_edited_run() {
  say "a file edited while the steps run saves no pass, and a run nothing edits saves all four"
  local repo lang name app edited saved stubs="$WORK/edit-stubs" edit="$WORK/edit"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$stubs" "$repo/tests"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
  for lang in typescript svelte javascript python rails rust ios shell; do
    mkdir -p "$repo/$lang/node_modules/.bin"
    cp "$stubs/npm" "$repo/$lang/node_modules/.bin/tsc"
    app="$(cd "$repo/$lang" && pwd)"
    for name in format lint build; do
      printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_$lang/$name"
    done
    printf '%s\n' '#!/usr/bin/env bash' "[ ! -f '$edit' ] || echo good >\"\$(cat '$edit')\"" >"$repo/bin/_$lang/test"
    for edited in "$app/app.txt" "$repo/bin/_$lang/added"; do
      echo bad >"$edited"
      printf '%s' "$edited" >"$edit"
      saved="$(passes_of "$repo")"
      expect_ok env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      grep -q "no sentinel: " "${LAST_LOG}" || die "$lang ci did not say it saved nothing"
      assert_eq "$(passes_of "$repo")" "$saved" "the passes $lang ci saved after an edit to $edited during its run"
      rm "$edit"
      echo bad >"$edited"
      expect_ok env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci skipped a tree no step had passed"
      grep -qF "(unchanged since it passed)" "${LAST_LOG}" && die "$lang ci held a pass for a tree no step had passed"
      grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci saved nothing for a run nothing edited"
      saved="$(passes_of "$repo")"
      run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      assert_eq "$LAST_RC $(cat "${LAST_LOG}")" "0 " "a second $lang ci with nothing edited"
      assert_eq "$(passes_of "$repo")" "$saved" "the passes after a second $lang ci"
    done
  done
  printf '%s\n' '#!/usr/bin/env bash' "[ ! -f '$edit' ] || echo good >'$repo/notes.txt'" >"$repo/tests/run"
  chmod +x "$repo/tests/run"
  echo bad >"$repo/notes.txt"
  : >"$edit"
  saved="$(passes_of "$repo")"
  expect_ok "$repo/bin/_root-tests"
  grep -q "root-suite: no sentinel: " "${LAST_LOG}" || die "the suite did not say it saved nothing"
  assert_eq "$(passes_of "$repo")" "$saved" "the passes the suite saved after an edit during its run"
  rm "$edit"
  expect_ok "$repo/bin/_root-tests"
  passes_of "$repo" | grep -q '^\./suite-' || die "the suite saved nothing for a run nothing edited"
}

test_folder_imports() {
  say "an app that imports a folder saves its pass, whatever the folder holds, and reruns when its types change"
  local repo app lang name stubs="$WORK/folder-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$stubs" "$repo/types" "$repo/kit/lib" "$repo/empty"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
  printf 'export interface User { name: string }\n' | tee "$repo/types/index.d.ts" "$repo/kit/lib/kit.d.ts" >/dev/null
  printf '{ "types": "./lib/kit.d.ts" }\n' >"$repo/kit/package.json"
  printf 'one\n' >"$repo/empty/notes.txt"
  for lang in typescript svelte javascript; do
    app="$repo/$lang"
    mkdir -p "$app/src" "$app/node_modules/.bin"
    cp "$stubs/npm" "$app/node_modules/.bin/tsc"
    app="$(cd "$app" && pwd)"
    printf '{ "scripts": { "test": "node --env-file=../empty --test" } }\n' >"$app/package.json"
    printf 'import "../../types";\nimport "../../kit";\nimport "../../empty";\n' >"$app/src/one.js"
    for name in format lint build test; do
      printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_$lang/$name"
    done
    for name in types/index.d.ts kit/lib/kit.d.ts empty/index.ts; do
      printf '\n' >>"$repo/$name"
      expect_ok env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci saved no pass after a change to $name"
      run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      assert_eq "$LAST_RC $(cat "${LAST_LOG}")" "0 " "a second $lang ci with nothing edited"
    done
    rm "$repo/empty/index.ts"
  done
}

test_second_hash() {
  say "the hash after the steps asks no tool again what it reads, and still sees each file outside change, come or go"
  local repo app lang case asked="$WORK/asked" edit="$WORK/second-edit"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/shared" "$repo/bin/stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/stubs/npm"
  chmod +x "$repo/bin/stubs/npm"
  for lang in typescript svelte; do
    app="$repo/$lang"
    mkdir -p "$app/src" "$app/node_modules/.bin"
    printf '{ "name": "app" }\n' >"$app/package.json"
    printf '{}\n' >"$app/tsconfig.json"
    printf 'import "../../shared/one.js";\nimport "../../shared/late.js";\n' >"$app/src/one.js"
    printf '%s\n' '#!/usr/bin/env bash' "echo asked >>'$asked'" "echo '$repo/shared/listed.ts'" >"$app/node_modules/.bin/tsc"
    chmod +x "$app/node_modules/.bin/tsc"
    app="$(cd "$app" && pwd)"
    for case in format lint build; do
      printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_$lang/$case"
    done
    printf '%s\n' '#!/usr/bin/env bash' "[ ! -f '$edit' ] || bash '$edit'" >"$repo/bin/_$lang/test"
    for case in "echo two >'$repo/shared/one.js'" "echo two >'$repo/shared/listed.ts'" "echo two >'$repo/shared/late.js'" \
      "rm '$repo/shared/one.js'" ""; do
      rm -rf "$repo/shared"
      mkdir -p "$repo/shared"
      printf 'one\n' | tee "$repo/shared/one.js" "$repo/shared/listed.ts" >/dev/null
      printf '%s\n' "$case" >"$edit"
      : >"$asked"
      expect_ok env PATH="$repo/bin/stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
      assert_eq "$(cat "$asked")" asked "the times a $lang run asked tsc what it reads"
      if [ -n "$case" ]; then
        grep -q "no sentinel: " "${LAST_LOG}" || die "$lang ci saved a pass although its steps ran: $case"
      else
        grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci saved nothing for a run nothing edited"
      fi
    done
  done
}

test_passes() {
  say "a sentinel is a file named by step and hash, in one store inside the repo's git folder"
  local repo report="$WORK/passes.report"
  repo="$(new_repo)"
  keep "$repo"
  cd "$repo" || return
  export PASSES_REPORT="$report"
  # shellcheck source=../../bin/lib/passes.sh
  . "$BIN_STUBS/bin/lib/passes.sh"
  assert_eq "$PASSES_DIR" "$(git rev-parse --path-format=absolute --git-common-dir)/ci-passes" "the store's folder"
  assert_eq "$(bash -c 'printf %s "${PASSES_REPORT-unset}"')" "unset" "the report file a step's own programs see"
  passes_held h1 format && die "a sentinel nothing saved was held"
  pass_save format h1
  pass_save lint h1
  assert_eq "$(passes_of "$repo")" "$(printf '%s\n' ./format-h1 ./lint-h1)" "the saved sentinels"
  passes_held h1 format lint build && die "a step with no sentinel was held beside two that have one"
  passes_held h2 format && die "a sentinel for another hash was held"
  passes_held h1 format lint || die "two saved sentinels were not held"
  assert_eq "$(cat "$report")" "$(printf '%s\n' "saved $PASSES_DIR/format-h1" "saved $PASSES_DIR/lint-h1" \
    "held $PASSES_DIR/format-h1" "held $PASSES_DIR/lint-h1")" "what a run reports it saved and held"
  pass_save build h2
  touch -t 202001010000 "$PASSES_DIR/format-h1" "$PASSES_DIR/lint-h1" "$PASSES_DIR/build-h2"
  passes_held h1 format lint || die "two old sentinels were not held"
  passes_prune
  assert_eq "$(passes_of "$repo")" "$(printf '%s\n' ./format-h1 ./lint-h1)" \
    "the sentinels a prune left: the old ones a run still holds"
  passes_clean
  assert_eq "$(passes_of "$repo")" "" "the sentinels a clean left"
  [ -d "$PASSES_DIR" ] || die "a clean removed the store's folder"
}

test_root_tests_changed() {
  say "bin/_root-tests --changed runs checks and tests/run and writes no sentinel"
  local repo saved
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/checks" "$repo/tests"
  cat >"$repo/checks/probe" <<EOF
#!/usr/bin/env bash
revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)
echo check-ran >"$repo/check.ran"
EOF
  cat >"$repo/tests/run" <<EOF
#!/usr/bin/env bash
set -euo pipefail
echo run-ran >"$WORK/run.ran"
EOF
  chmod +x "$repo/checks/probe" "$repo/tests/run"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "suite"
  expect_ok "$repo/bin/_root-tests"
  saved="$(passes_of "$repo")"
  grep -qE '^\./suite-[0-9a-f]{64}$' <<<"$saved" || die "bin/_root-tests wrote no sentinel"
  rm -f "$repo/check.ran" "$WORK/run.ran"
  expect_ok "$repo/bin/_root-tests" --changed
  [ -f "$repo/check.ran" ] || die "bin/_root-tests --changed skipped checks/"
  [ -f "$WORK/run.ran" ] || die "bin/_root-tests --changed skipped tests/run"
  assert_eq "$(passes_of "$repo")" "$saved" "bin/_root-tests --changed wrote a sentinel"
}

test_changed_files_helper() {
  say "changed_files lists existing changed and new files, skips excluded folders and nested apps, and deleted_twin_findings uses bin/ci"
  local repo out
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/sub" "$repo/node_modules/pkg" "$repo/web/src"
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

removed_folder_findings() {
  local target="$1" folder="$2" path
  while IFS= read -r -d '' path; do
    [ -f "$target/$path" ] || continue
    if [[ "$path" == *"$folder"* ]]; then
      printf 'removed folder present: %s\n' "$path"
    fi
    if grep -qF -- "$folder" "$target/$path"; then
      printf 'removed folder mentioned: %s\n' "$path"
    fi
  done < <(git -C "$target" ls-files -z)
}

test_no_removed_folders() {
  say "no tracked file is in or mentions a removed folder"
  local findings scratch folder
  for folder in ".flow-""states" "start""er/"; do
    findings="$(removed_folder_findings "$BIN_STUBS" "$folder")"
    assert_eq "$findings" "" "tracked repo files in or mentioning $folder"
    scratch="$(new_repo)"
    keep "$scratch"
    mkdir -p "$scratch/${folder%/}/main"
    : >"$scratch/${folder%/}/main/pass"
    printf 'skip %s here\n' "$folder" >"$scratch/note.txt"
    git -C "$scratch" add -f "${folder%/}" note.txt
    git -C "$scratch" commit -q -m "plant"
    findings="$(removed_folder_findings "$scratch" "$folder" | sort)"
    assert_eq "$findings" "$(printf '%s\n' "removed folder mentioned: note.txt" "removed folder present: ${folder%/}/main/pass")" \
      "planted folder and mention detection for $folder"
  done
}

removed_changed_findings() {
  local target="$1" root_cmd="bin/""changed" root_helper="bin/_root-""changed" lang path pat
  local names=("$root_cmd" "$root_helper")
  for lang in shell typescript svelte javascript python rails rust ios; do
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
