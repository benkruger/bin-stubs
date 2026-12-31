#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_test_warnings() {
  local app warning
  committed_app
  for warning in '"the call is slow"' '"a leak", "MaxListenersExceededWarning"' '"old", "DeprecationWarning"'; do
    warning_test "$warning"
    expect_fail leaf_only test ci --force
    said "step 'test' printed a warning" "ci passed a test that warned $warning"
    grep -qE "^\(node:[0-9]+\) (MaxListenersExceeded|Deprecation)?Warning: (the call is slow|a leak|old)$" "${LAST_LOG}" ||
      die "$lang ci did not show the warning $warning"
  done
  expect_fail leaf_only test ci --changed
  said "step 'test' printed a warning" "ci --changed passed a test that warned"
  warning_test '"new", "ExperimentalWarning"'
  expect_ok leaf_only test ci --force
  NO_COLOR=1 FORCE_COLOR=1 expect_ok leaf_only test ci --changed
}

warning_test() {
  git -C "$app" checkout -q -- "$TWIN"
  printf '%s\n' '' 'test("warns", () => {' "  Reflect.get(globalThis, \"process\").emitWarning($1);" '});' >>"$app/$TWIN"
}

section_child_warnings() {
  local app
  committed_app
  child_test pipe 'if (!said.includes("the flag is old")) throw new Error(said);'
  expect_ok leaf_only test ci --force
  child_test inherit 'if (said) throw new Error(said);'
  expect_fail leaf_only test ci --force
  said "step 'test' printed a warning" "ci passed a child's warning no test caught"
}

child_test() {
  git -C "$app" checkout -q -- "$TWIN"
  printf '%s\n' '' 'test("the command warns about its old flag", () => {' \
    "  const code = 'process.stderr.write(process.env.NODE_OPTIONS ?? \"\"); process.emitWarning(\"the flag is old\")';" \
    '  const { spawnSync } = Reflect.get(globalThis, "process").getBuiltinModule("node:child_process");' \
    "  const run = spawnSync(\"node\", [\"-e\", code], { encoding: \"utf8\", stdio: \"$1\" });" \
    '  const said = run.stderr ?? "";' \
    '  if (said && !said.startsWith("(node:")) throw new Error(said);' "  $2" '});' >>"$app/$TWIN"
}

section_build_warnings() {
  local app warning
  committed_app
  for warning in "echo npm warn planted" "echo Warning: planted" "node -e \"process.emitWarning('planted')\""; do
    npm_set "scripts.build=$warning"
    expect_fail leaf_only build ci --force
    said "step 'build' printed a warning" "ci passed a build that printed: $warning"
  done
}

section_moved() {
  local app
  committed_app
  mv "$app/$SOURCE" "$app/src/index.mjs"
  perl -pi -e 's{\.\./src/index\.js}{../src/index.mjs}' "$app/$TWIN"
  expect_ok leaf ci --changed
}

section_docs() {
  local app
  committed_app
  plant guide.md 'notes'
  save_all guide
  plant guide.md '# Guide'
  expect_ok leaf ci --changed
  said "[4/4] test ✓" "ci --changed did not run its steps on a changed document"
  rm "$app/guide.md"
  expect_ok leaf ci --changed
  said "[1/4] format ✓" "ci --changed did not run its steps on a deleted document"
}

run_sections smoke same_checks test_warnings child_warnings build_warnings changed_lint twinless deleted moved docs
