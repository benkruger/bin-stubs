#!/usr/bin/env bash

load language seeds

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
  warning_test "$spec" "tries a new API" '"new", "ExperimentalWarning"'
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
  bash -c 'set -o pipefail; . "$1"; printed_warning "$NODE_WARNINGS" "$2"' _ "$BIN_STUBS/bin/lib/warnings.sh" "$WORK/warned"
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
  printf 'lts/*\n' >"$app/.nvmrc"
  expect_fail node_pinned "$lang" "$app"
  grep -qF "toolchain: .nvmrc holds \"lts/*\", not a version; pin Node with: node --version | sed 's/^v//' > .nvmrc" "${LAST_LOG}" ||
    die "$lang did not say how to replace a pin that names no version"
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
