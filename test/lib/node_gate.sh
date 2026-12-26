#!/usr/bin/env bash

node_saying() {
  local dir="$1" version="$2" node
  node="$(command -v node)"
  mkdir -p "$dir"
  cat >"$dir/node" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = --version ]; then
  echo v$version
  exit 0
fi
exec "$node" "\$@"
EOF
  chmod +x "$dir/node"
}

warning_test() {
  printf '%s\n' '' "test(\"$2\", () => {" "  Reflect.get(globalThis, \"process\").emitWarning($3);" '});' >>"$1"
}

node_spec_of() {
  case "$1" in
    typescript) printf 'tests/add.test.ts\n' ;;
    javascript) printf 'tests/index.test.js\n' ;;
    svelte) printf 'tests/Add.test.js\n' ;;
  esac
}

section_node_warnings() {
  local lang="$1" app spec warning
  committed_app
  spec="$app/$(node_spec_of "$lang")"
  cp "$spec" "$WORK/spec.keep"
  warning_test "$spec" "prints (node:12) DeprecationWarning: old" '"new", "ExperimentalWarning"'
  expect_ok leaf_only test "$app" "$lang" ci --force
  NO_COLOR=1 FORCE_COLOR=1 expect_ok leaf_only test "$app" "$lang" ci --changed
  for warning in '"the call is slow"' '"a leak", "MaxListenersExceededWarning"'; do
    cp "$WORK/spec.keep" "$spec"
    warning_test "$spec" "warns" "$warning"
    expect_fail leaf_only test "$app" "$lang" ci --force
    grep -q "step 'test' printed a warning" "${LAST_LOG}" || die "$lang ci passed a test that warned $warning"
    grep -qE "^\(node:[0-9]+\) (MaxListenersExceeded)?Warning: (the call is slow|a leak)$" "${LAST_LOG}" ||
      die "$lang ci did not show the warning $warning"
  done
  expect_fail leaf_only test "$app" "$lang" ci --changed
  grep -q "step 'test' printed a warning" "${LAST_LOG}" || die "$lang ci --changed passed a test that warned"
  cp "$WORK/spec.keep" "$spec"
  child_test "$spec" pipe 'if (!said.includes("the flag is old")) throw new Error(said);'
  expect_ok leaf "$app" "$lang" test --all
  expect_ok leaf_only test "$app" "$lang" ci --force
  cp "$WORK/spec.keep" "$spec"
  child_test "$spec" inherit 'if (said) throw new Error(said);'
  expect_fail leaf_only test "$app" "$lang" ci --force
  grep -q "step 'test' printed a warning" "${LAST_LOG}" || die "$lang ci passed a child's warning no test caught"
  mv "$WORK/spec.keep" "$spec"
}

child_test() {
  printf '%s\n' '' 'test("the command warns about its old flag", () => {' \
    "  const code = 'process.stderr.write(process.env.NODE_OPTIONS ?? \"\"); process.emitWarning(\"the flag is old\")';" \
    '  const { spawnSync } = Reflect.get(globalThis, "process").getBuiltinModule("node:child_process");' \
    "  const run = spawnSync(\"node\", [\"-e\", code], { encoding: \"utf8\", stdio: \"$2\" });" \
    '  const said = run.stderr ?? "";' \
    '  if (said && !said.startsWith("(node:")) throw new Error(said);' "  $3" '});' >>"$1"
  expect_ok leaf "$app" "$lang" format "${1#"$app"/}"
}

warned() {
  printf '%b\n' "$1" >"$WORK/warned"
  bash -c 'cd "$1"; . "$2"; printed_warning "$NODE_WARNINGS" "$3"' _ "$WORK/titled/app" "$BIN_STUBS/bin/lib/warnings.sh" "$WORK/warned"
}

test_node_warnings() {
  say "a line Node or npm warns on is told from a test's title"
  local line
  git init -q "$WORK/titled"
  mkdir "$WORK/titled/app" "$WORK/titled/shared"
  printf '%s\n' 'test("prints (node:12) Warning: x", () => {});' >"$WORK/titled/app/a.test.js"
  printf '%s\n' 'export const said = /\(node:13\) Warning: x/;' >"$WORK/titled/shared/said.js"
  git -C "$WORK/titled" add shared
  for line in '(node:512) Warning: the call is slow' '(node:512) [DEP0040] DeprecationWarning: old' '(node:512) Slow: the call' \
    '# (node:512) Warning: under TAP' '··(node:512) Warning: after dots' 'npm warn old lockfile' 'Warning: a slow page' \
    '(node:512) ExperimentalWarning: new\n(node:512) Warning: slow' '  ..(node:512) [DEP0999] DeprecationWarning: old' \
    '[WebServer] (node:512) [DEP0999] DeprecationWarning: old' '[the api] (node:512) Warning: slow' '[0] (node:512) Warning: slow' \
    '[svelte] state_proxy_equality_mismatch' '\033[33m(node:512) Warning: slow' 'half a line (node:512) Warning: slow' '✓ prints (node:12) Warning: x\n[0] (node:1) Warning: x'; do
    expect_ok warned "$line"
  done
  for line in '✔ adds without a DeprecationWarning (0.1ms)' '  ✓ prints (node:12) Warning: x' '(node:512) ExperimentalWarning: new' \
    '# (node:512) [X] ExperimentalWarning: new' '# Subtest: prints (node:12) Warning: x' '(node:12) Warning: x' \
    '[0] (node:13) Warning: x' ''; do
    expect_fail warned "$line"
  done
}

building() {
  jq -n --arg said "$1" '{scripts: {build: "printf \($said | @sh)"}}' >"$WORK/built/package.json"
  bash -c 'set -euo pipefail; cd "$1"; . "$2/tmp.sh"; . "$2/warnings.sh"; app_build' _ "$WORK/built" "$BIN_STUBS/bin/lib"
}

test_app_build() {
  say "a warning the app's own build prints fails it, and a notice of a large chunk or a slow plugin does not"
  mkdir "$WORK/built"
  expect_ok building '[INFO] mine\n[PLUGIN_TIMINGS] JavaScript callbacks ran for 3.3s\n(!) Some chunks are larger than 500 kB after minification. Consider:\n'
  expect_fail building '\033[33m[INEFFECTIVE_DYNAMIC_IMPORT] src/a.ts is also statically imported\033[39m\n[EVAL] Use of eval\n\n(!) outDir is not inside project root\n'
  assert_eq "$(tail -n 4 "$LAST_LOG")" "bin/build: the app's build printed a warning; a warning fails the gate:
[INEFFECTIVE_DYNAMIC_IMPORT] src/a.ts is also statically imported
[EVAL] Use of eval
(!) outDir is not inside project root" "the warnings an app's build prints"
}

section_node_deletions() {
  local lang="$1" app ext=js ending=.js name
  committed_app
  if [ "$lang" = typescript ]; then
    ext=ts ending=""
  fi
  doubling "$app/src/gone.$ext"
  printf 'export { double } from "./gone%s";\n' "$ending" >"$app/src/uses.$ext"
  for name in gone uses; do
    doubling_twin "$app/tests/$name.test.$ext" "../src/$name$ending" "$lang"
  done
  expect_ok leaf "$app" "$lang" ci --changed
  git -C "$app" add -A .
  git -C "$app" commit -q -m "a source another imports"
  rm "$app/src/gone.$ext" "$app/tests/gone.test.$ext"
  expect_fail leaf_only test "$app" "$lang" ci --changed
  grep -q "step 'test' failed" "${LAST_LOG}" || die "$lang ci --changed ran no test after a deletion"
  printf '\nMore.\n' >>"$app/README.md"
  expect_fail leaf_only test "$app" "$lang" ci --changed
  grep -q "step 'test' failed" "${LAST_LOG}" || die "$lang ci --changed ran no test after a deletion beside an edit"
  git -C "$app" reset -q --hard HEAD~1
  rm "$app/README.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed skipped its steps when only a deletion changed"
  git -C "$app" checkout -q -- README.md
  expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(cat "${LAST_LOG}")" "" "what $lang ci --changed prints with nothing changed"
  node_renames "$app" "$lang" "$ext" "$ending"
}

node_renames() {
  local app="$1" lang="$2" ext="$3" ending="$4"
  doubling "$app/src/my page.$ext"
  doubling_twin "$app/tests/my page.test.$ext" "../src/my page$ending" "$lang"
  git -C "$app" add -A .
  git -C "$app" commit -q -m "a source with a space in its name"
  git -C "$app" mv "src/my page.$ext" "src/our page.$ext"
  git -C "$app" mv "tests/my page.test.$ext" "tests/our page.test.$ext"
  doubling_twin "$app/tests/our page.test.$ext" "../src/our page$ending" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed ran no test after a rename"
  git -C "$app" reset -q --hard HEAD
  git -C "$app" mv "src/my page.$ext" "src/our page.$ext"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -qxF "bin/ci: no source for test tests/my page.test.$ext" "${LAST_LOG}" || die "$lang ci --changed passed a test its renamed source left behind"
  grep -qxF "bin/ci: no mirrored test for src/our page.$ext → tests/our page.test.$ext" "${LAST_LOG}" ||
    die "$lang ci --changed passed a source renamed without its test"
  git -C "$app" reset -q --hard HEAD
  rm "$app/tests/my page.test.$ext"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -qxF "bin/ci: no mirrored test for src/my page.$ext → tests/my page.test.$ext" "${LAST_LOG}" ||
    die "$lang ci --changed passed a source whose test was deleted"
  rm "$app/src/my page.$ext"
  expect_ok leaf_only test "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed ran no test after a source and its test were deleted"
  git -C "$app" reset -q --hard HEAD~1
}

node_pinned() {
  CI="" FLOW_CHECKED_APP="" NVM_DIR="$WORK/nvm-switch" PATH="$WORK/node-first:$PATH" \
    bash -c 'set -euo pipefail; . "$1"; toolchain_check "$2"; printf "active %s\n" "$TOOLCHAIN_VERSION"' _ \
    "$BIN_STUBS/bin/_$1/lib/toolchain.sh" "$2"
}

node_pins() {
  local app="$1" lang="$2" pin stubbed="$WORK/node-first:$PATH"
  mv "$app/.nvmrc" "$WORK/nvmrc.keep"
  node_saying "$WORK/node-first" 26.15.1
  mkdir -p "$WORK/nvm-switch"
  printf 'nvm() { echo "$*" >>"%s"; }\n' "$WORK/nvm-switch/calls" >"$WORK/nvm-switch/nvm.sh"
  for pin in 26 26.15 26.15.1 v26 v26.15.1; do
    printf '%s\n' "$pin" >"$app/.nvmrc"
    expect_ok node_pinned "$lang" "$app"
    grep -qxF "active 26.15.1" "${LAST_LOG}" || die "$lang did not name the Node a pin of $pin runs on"
  done
  [ ! -e "$WORK/nvm-switch/calls" ] || die "$lang asked nvm to switch away from a Node its pin already fits"
  for pin in 2 26.1 25 26.15.10; do
    printf '%s\n' "$pin" >"$app/.nvmrc"
    expect_fail node_pinned "$lang" "$app"
    grep -qF "node 26.15.1 is active but .nvmrc pins $pin; install it with: nvm install $pin" "${LAST_LOG}" ||
      die "$lang ran Node 26.15.1 on a pin of $pin"
  done
  grep -qxF "use 25" "$WORK/nvm-switch/calls" || die "$lang did not ask nvm for a Node its pin fits"
  for pin in 'lts/*' node 26.x ''; do
    printf '%s\n' "$pin" >"$app/.nvmrc"
    expect_fail node_pinned "$lang" "$app"
    grep -qF "toolchain: .nvmrc holds \"$pin\", not a version; pin Node with: node --version | sed 's/^v//' > .nvmrc" "${LAST_LOG}" ||
      die "$lang did not say how to replace a pin of \"$pin\""
  done
  printf '26\n' >"$app/.nvmrc"
  CI="" PATH="$stubbed" expect_ok leaf "$app" "$lang" ci
  CI="" PATH="$stubbed" expect_ok leaf "$app" "$lang" ci
  ! grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci ran again with nothing changed"
  node_saying "$WORK/node-first" 26.16.0
  CI="" PATH="$stubbed" expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci kept a pass saved on another Node"
  rm -r "$WORK/node-first" "$WORK/nvm-switch"
  mv "$WORK/nvmrc.keep" "$app/.nvmrc"
}

test_checked_steps() {
  say "a test runs a step on its own as bin/ci does, with the toolchain and package checks made"
  local app="$WORK/steps" script
  mkdir -p "$app/bin/_javascript"
  git init -q "$app"
  for script in format lint build test ci dependencies; do
    printf '%s\n' '#!/usr/bin/env bash' "echo \"$script \${FLOW_CHECKED_APP:-checks}\"" >"$app/bin/_javascript/$script"
    chmod +x "$app/bin/_javascript/$script"
    CHECKED_STEPS="" leaf "$app" javascript "$script" >>"$WORK/plain"
    CHECKED_STEPS=1 leaf "$app" javascript "$script" >>"$WORK/checked"
  done
  assert_eq "$(cut -d' ' -f2 "$WORK/plain" | sort -u)" "checks" "the steps that make their own checks"
  assert_eq "$(tr '\n' ' ' <"$WORK/checked")" \
    "format $app lint $app build $app test $app ci checks dependencies checks " "the steps told their checks are made"
}
