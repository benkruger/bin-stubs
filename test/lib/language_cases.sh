#!/usr/bin/env bash

orphan_test() {
  local app="$1" lang="$2"
  case "$lang" in
    typescript)
      ORPHAN=tests/ghost.test.ts
      idle_test ghost 1 >"$app/$ORPHAN"
      ;;
    javascript)
      ORPHAN=tests/ghost.test.js
      printf '%s\n' 'import test from "node:test";' '' 'test("ghost", () => {});' >"$app/$ORPHAN"
      ;;
    rails)
      ORPHAN=test/models/ghost_test.rb
      printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class GhostTest < ActiveSupport::TestCase' \
        "  test 'ghost' do" '    assert_equal 1, 1' '  end' 'end' >"$app/$ORPHAN"
      ;;
    shell)
      ORPHAN=test/ghost_test.sh
      printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$app/$ORPHAN"
      chmod +x "$app/$ORPHAN"
      ;;
    *) return 1 ;;
  esac
}

section_strays() {
  local lang="$1" app
  committed_app
  mkdir "$app/docs"
  printf 'notes\n' >"$app/docs/notes.txt"
  expect_fail leaf "$app" "$lang" test docs
  grep -qE "^bin/test: docs holds no (shell )?source or test$" "${LAST_LOG}" || die "$lang test passed a folder with nothing to test"
  rm -r "$app/docs"
  if [ "$lang" != shell ]; then
    expect_fail leaf "$app" "$lang" test nosuch
    grep -q "nosuch" "${LAST_LOG}" || die "$lang test did not name a mistyped test"
  fi
  if orphan_test "$app" "$lang"; then
    expect_fail leaf "$app" "$lang" test "$ORPHAN"
    grep -qF "bin/test: no source for test $ORPHAN" "${LAST_LOG}" || die "$lang test passed a test with no source"
    [ "$lang" != shell ] || expect_fail leaf "$app" "$lang" test --all
    grep -qF "no source for test $ORPHAN" "${LAST_LOG}" || die "$lang test --all passed a test with no source"
    rm "$app/$ORPHAN"
  fi
  case "$lang" in
    typescript)
      outside_link "$app" typescript ts ../src/shared
      vitest_strays "$app"
      ;;
    svelte | javascript) outside_link "$app" "$lang" js ../src/shared.js ;;
    rails) rails_strays "$app" ;;
    shell)
      mkdir -p "$app/tools" "$app/test/tools"
      printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo go' | tee "$app/tools/go" >"$app/test/tools/go_test.sh"
      chmod +x "$app/tools/go" "$app/test/tools/go_test.sh"
      expect_ok leaf "$app" "$lang" test tools
      grep -qxF "bin/test: 1 passed" "${LAST_LOG}" || die "shell test given a folder of scripts did not run their test"
      ;;
    python)
      mv "$app/tests" "$WORK/tests.keep"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: no tests/ directory" "${LAST_LOG}" || die "python test passed an app with no tests"
      ;;
  esac
}

vitest_strays() {
  local app="$1"
  idle_test stray 1 >"$app/src/stray.test.ts"
  expect_fail leaf "$app" typescript test src/stray.test.ts
  grep -qF "bin/test: src/stray.test.ts is not a twin test" "${LAST_LOG}" || die "typescript test passed a test outside tests/"
  rm "$app/src/stray.test.ts"
  printf 'export default { test: { setupFiles: ["./src/setup.ts"], coverage: { include: ["src/add.ts"] } } };\n' \
    >"$app/vitest.config.ts"
  printf 'export {};\n' >"$app/src/setup.ts"
  idle_test setup 1 >"$app/tests/setup.test.ts"
  expect_ok leaf "$app" typescript test --all
  doubling "$app/src/double.ts"
  doubling_twin "$app/tests/double.test.ts" "../src/double" typescript
  expect_fail leaf "$app" typescript test --all
  grep -qE "^bin/test: src/double.ts has no coverage row .*; check coverage.include \(.*\) in the app's Vitest config$" "${LAST_LOG}" ||
    die "typescript test did not say its Vitest config leaves a source out"
}

outside_link() {
  local app="$1" lang="$2" ext="$3" from="$4"
  doubling "${app%/*}/shared.$ext"
  ln -s "../../shared.$ext" "$app/src/shared.$ext"
  doubling_twin "$app/tests/shared.test.$ext" "$from" "$lang"
  expect_fail leaf "$app" "$lang" test --all
  grep -qF "bin/test: src/shared.$ext links to a file bin/test does not measure in this app" "${LAST_LOG}" ||
    die "$lang test passed a link to a file outside the app"
  rm "$app/src/shared.$ext" "$app/tests/shared.test.$ext"
}

rails_strays() {
  local app="$1"
  printf '\n' >>"$app/app/models/add.rb"
  printf '\n' >>"$app/test/models/add_test.rb"
  expect_ok leaf "$app" rails test
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "rails test did not hold the changed source to the bar"
  mkdir -p "$app/script"
  printf '%s\n' '# frozen_string_literal: true' '' 'class StrayTest < ActiveSupport::TestCase' 'end' >"$app/script/stray_test.rb"
  expect_fail leaf "$app" rails test
  grep -q "script/stray_test.rb" "${LAST_LOG}" || die "rails test passed a changed test outside test/"
}

section_docs() {
  local lang="$1" app
  committed_app
  printf 'notes\n' >"$app/guide.md"
  git -C "$app" add guide.md
  git -C "$app" commit -q -m guide
  printf '# Guide\n' >"$app/guide.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed did not run its steps on a changed document"
  if [ "$lang" = shell ]; then
    printf '[ "$#" -eq 0 ]\n' >>"$app/test/run"
    expect_ok leaf "$app" "$lang" ci --changed
    printf 'false\n' >>"$app/test/run"
    expect_fail leaf "$app" "$lang" ci --changed
    grep -qF "[4/4] test ✗" "${LAST_LOG}" || die "shell ci --changed did not run a changed test/run"
    return 0
  fi
  rm "$app/guide.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[1/4] format ✓" "${LAST_LOG}" || die "$lang ci --changed did not run its steps on a deleted document"
}

section_answers() {
  local lang="$1" app
  committed_app
  audit_on_skip "$app" "$lang"
  expect_ok leaf "$app" "$lang" build
  printf '1.0.0\n' >"$app/.nvmrc"
  CI="" expect_fail leaf "$app" "$lang" ci
  grep -qE "gate RED \(main\) — the toolchain does not match its pin \(above\)\.$" "${LAST_LOG}" ||
    die "$lang ci did not say its toolchain does not match"
}

says() {
  local want="$1" what="$2"
  shift 2
  run_log "$@"
  [ "${LAST_RC}" -ne 0 ] || die "$what passed"
  grep -qF "$want" "${LAST_LOG}" || die "$what did not say \"$want\": $(cat "${LAST_LOG}")"
}

toolchain_probe() {
  CI="" FLOW_CHECKED_APP="" NVM_DIR="$WORK/no-nvm" bash -c 'set -euo pipefail; . "$1"; "$2" "$3"' _ \
    "$BIN_STUBS/bin/_$1/lib/toolchain.sh" "$2" "$3"
}

saying() {
  mkdir -p "${1%/*}"
  printf '%s\n' '#!/usr/bin/env bash' "${@:2}" >"$1"
  chmod +x "$1"
}

test_node_toolchain_missing() {
  say "the Node toolchain check names a missing Node, npm or lockfile"
  local app="$WORK/node-app" stubs="$WORK/node-tools"
  mkdir -p "$app/node_modules"
  git init -q "$app"
  printf '26\n' >"$app/.nvmrc"
  printf '{ "packageManager": "npm@11.0.0" }\n' >"$app/package.json"
  saying "$stubs/node" 'exit 1'
  saying "$stubs/npm" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: node is not installed; .nvmrc pins 26 (nvm install 26)" "a computer with no Node" \
    toolchain_probe javascript toolchain_check "$app"
  saying "$stubs/node" 'echo v26.1.0'
  PATH="$stubs:$PATH" says "toolchain: npm is not installed; package.json pins npm@11.0.0" "a computer with no npm" \
    toolchain_probe javascript toolchain_check "$app"
  saying "$stubs/npm" 'exit 0'
  PATH="$stubs:$PATH" says "packages: package-lock.json is missing; run bin/dependencies" "an app with no lockfile" \
    toolchain_probe javascript packages_check "$app"
}

test_node_options() {
  say "the Node scripts drop the options that hide warnings, and read npm's version through its links"
  local dir="$WORK/npm-links" lib="$BIN_STUBS/bin/_javascript/lib/toolchain.sh"
  assert_eq "$(NODE_OPTIONS="--max-old-space-size=4096 --disable-warning ExperimentalWarning --no-warnings" \
    bash -c '. "$1"; printf "%s" "$NODE_OPTIONS"' _ "$lib")" "--max-old-space-size=4096" "the options kept"
  saying "$dir/pkg/bin/npm-cli.js" 'exit 1'
  printf '{ "name": "npm", "version": "9.9.9" }\n' >"$dir/pkg/package.json"
  mkdir -p "$dir/links" "$dir/path"
  ln -s ../pkg/bin/npm-cli.js "$dir/links/npm"
  ln -s "$dir/links/npm" "$dir/path/npm"
  assert_eq "$(PATH="$dir/path:$PATH" bash -c '. "$1"; pm_version npm' _ "$lib")" "9.9.9" "the version of a linked npm"
}

test_rails_toolchain() {
  say "the Rails toolchain check names a Ruby its pin does not match"
  local app="$WORK/ruby-app" stubs="$WORK/ruby-tools"
  mkdir -p "$app"
  printf '3.4.0\n' >"$app/.ruby-version"
  saying "$stubs/ruby" 'printf 3.3.0'
  PATH="$stubs:$PATH" says "toolchain: Ruby 3.3.0 is active but .ruby-version pins 3.4.0; install it with: rbenv install 3.4.0" \
    "another Ruby" toolchain_probe rails toolchain_check "$app"
}

test_rust_toolchain_missing() {
  say "the Rust toolchain check names a missing rustc"
  local app="$WORK/rust-app" stubs="$WORK/rust-tools"
  mkdir -p "$app"
  printf '[toolchain]\nchannel = "1.90"\n' >"$app/rust-toolchain.toml"
  saying "$stubs/rustc" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: rustc is not installed; rust-toolchain.toml pins 1.90" "a computer with no rustc" \
    toolchain_probe rust toolchain_check "$app"
}

test_rust_llvm() {
  mac_only test_rust_llvm || return 0
  say "Rust's bin/test uses the installed llvm-cov when there is no rustup"
  local app="$WORK/llvm-app" stubs="$WORK/llvm-tools"
  mkdir -p "$app"
  saying "$stubs/cargo" "echo \"with \$LLVM_COV and \$LLVM_PROFDATA\""
  saying "$stubs/llvm-cov" 'exit 0'
  saying "$stubs/llvm-profdata" 'exit 0'
  ln -s "$(command -v bash)" "$stubs/bash"
  run_log env -u LLVM_COV PATH="$stubs:/usr/bin:/bin" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_rust/test" -p core
  grep -qxF "with $stubs/llvm-cov and $stubs/llvm-profdata" "${LAST_LOG}" || die "Rust's bin/test did not find llvm-cov: $(cat "${LAST_LOG}")"
}

test_ios_toolchain_missing() {
  say "the iOS toolchain check names an Xcode that is not selected, and a test run with nowhere to run"
  local app="$WORK/no-xcode" stubs="$WORK/no-xcode-tools"
  mkdir -p "$app"
  printf '26.1\n' >"$app/.xcode-version"
  saying "$stubs/xcodebuild" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: Xcode is not selected; .xcode-version pins 26.1 (xcodes select 26.1)" "a computer with no Xcode" \
    toolchain_probe ios toolchain_check "$app"
  saying "$stubs/xcodebuild" 'printf "%s\n" "Ineligible destinations for the \"App\" scheme:" "{ platform:macOS, id:00-11, name:My Mac }"'
  PATH="$stubs:$PATH" says "xcodebuild lists no iOS Simulator or Mac to run App on; set IOS_DESTINATION" "a scheme with no destination" \
    env -u IOS_DESTINATION bash -c '. "$1"; XCODE_ARGS=(-project App.xcodeproj -scheme App); xcode_destination "$2"' _ \
    "$BIN_STUBS/bin/_ios/lib/xcode.sh" "$app"
}

test_ios_bundles() {
  mac_only test_ios_bundles || return 0
  say "iOS's bin/test measures every test bundle, and fails when it cannot read the coverage or finds no project"
  local app="$WORK/bundle-app" stubs="$WORK/bundle-tools" calls="$WORK/bundle-calls" name
  mkdir -p "$app/Sources/App"
  git init -q "$app"
  app="$(cd "$app" && pwd -P)"
  run_ios() { run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_ios/test" "$@"; }
  run_ios
  assert_rc 1 "iOS bin/test with no project"
  grep -qxF "bin/test: no xcodeproj, workspace, or Package.swift" "${LAST_LOG}" || die "iOS bin/test did not say there is no project"
  : >"$app/Package.swift"
  printf 'let one = 1\n' >"$app/Sources/App/One.swift"
  for name in A B Renamed; do
    mkdir -p "$app/.build/debug/$name.xctest/Contents/MacOS"
    : >"$app/.build/debug/$name.xctest/Contents/MacOS/$name"
  done
  : >"$app/.build/default.profdata"
  saying "$stubs/swift" "if [ \"\$1\" = package ]; then echo '{\"name\":\"App\",\"targets\":[{\"name\":\"A\",\"type\":\"test\"},{\"name\":\"B\",\"type\":\"test\"}]}'" \
    "else echo \"swift \$*\"; fi"
  saying "$stubs/xcrun" "echo \"\$*\" >\"$calls\"" \
    "echo '{\"data\":[{\"files\":[{\"filename\":\"$app/Sources/App/One.swift\",\"summary\":{\"lines\":{\"count\":1,\"covered\":1}}},{\"filename\":\"$app/Sources/App/Kind.swift\",\"summary\":{\"lines\":{\"count\":0,\"covered\":0}}}]}]}'"
  run_ios
  assert_rc 0 "iOS bin/test with two bundles"
  grep -qF "MacOS/A -object .build/debug/" "$calls" || die "iOS bin/test left a test bundle out: $(cat "$calls")"
  ! grep -q "Renamed" "$calls" || die "iOS bin/test read the bundle of a test target the package no longer has"
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "iOS bin/test did not hold the source to the bar"
  run_ios --filter One -- Sources
  grep -qE "^swift test .* --filter One -- Sources$" "${LAST_LOG}" || die "iOS bin/test dropped what follows --"
  saying "$stubs/xcrun" 'exit 1'
  run_ios
  assert_rc 1 "iOS bin/test whose llvm-cov fails"
  grep -qxF "bin/test: llvm-cov could not export the coverage" "${LAST_LOG}" || die "iOS bin/test did not say the coverage was not read"
  mkdir "$app/App.xcodeproj"
  saying "$stubs/xcodebuild" 'exit 0'
  saying "$stubs/xcrun" "echo '{\"targets\":[{\"name\":\"App.app\",\"files\":[{\"path\":\"$app/Sources/App/One.swift\",\"lineCoverage\":1},{\"path\":\"$app/.build/checkouts/Dep/Dep.swift\",\"lineCoverage\":0.5}]}]}'"
  IOS_DESTINATION="id=1" run_ios
  assert_rc 0 "iOS bin/test whose Xcode report lists a package's own file"
}

kinds_of() {
  bash -c 'cd "$1" || exit; . "$2"; shift 2; for path in "$@"; do
    if is_test "$path"; then echo "$path test"; elif is_source "$path"; then echo "$path source"; else echo "$path neither"; fi; done' _ "$@"
}

test_file_kinds() {
  say "JavaScript and Svelte tell a test from a source by its name, in every common form"
  local dir="$WORK/kinds"
  mkdir -p "$dir"
  git init -q "$dir"
  assert_eq "$(kinds_of "$dir" "$BIN_STUBS/bin/_javascript/lib/sources.sh" test-a.js lib/test-a.js tests/a_test.js src/a.js)" \
    $'test-a.js test\nlib/test-a.js test\ntests/a_test.js test\nsrc/a.js source' "JavaScript's kinds"
  assert_eq "$(kinds_of "$dir" "$BIN_STUBS/bin/_svelte/lib/sources.sh" src/a.spec.ts src/a.d.ts src/a.ts)" \
    $'src/a.spec.ts test\nsrc/a.d.ts neither\nsrc/a.ts source' "Svelte's kinds"
}
