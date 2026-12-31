#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

test_ios_bundles() {
  say "iOS's bin/test measures every test bundle"
  local app="$WORK/bundle-app" stubs="$WORK/bundle-tools" calls="$WORK/bundle-calls" name
  mkdir -p "$app/Sources/App"
  git init -q "$app"
  give_bin ios "$app"
  app="$(cd "$app" && pwd -P)"
  run_ios() { run_log env PATH="$stubs:$PATH" FLOW_CHECKED_APP="$app" "$app/bin/test"; }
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
    "echo '{\"data\":[{\"files\":[{\"filename\":\"$app/Sources/App/One.swift\",\"summary\":{\"lines\":{\"count\":1,\"covered\":1}}}]}]}'"
  run_ios
  assert_rc 0 "iOS bin/test with two bundles"
  grep -qF "MacOS/A -object .build/debug/" "$calls" || die "iOS bin/test left a test bundle out: $(cat "$calls")"
  ! grep -q "Renamed" "$calls" || die "iOS bin/test read the bundle of a test target the package no longer has"
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "iOS bin/test did not hold the source to the bar"
  mkdir "$app/App.xcodeproj"
  saying "$stubs/xcodebuild" 'echo "{ platform:macOS, arch:arm64, id:00-11, name:My Mac }"'
  saying "$stubs/xcrun" "echo '{\"targets\":[{\"name\":\"App.app\",\"files\":[{\"path\":\"$app/Sources/App/One.swift\",\"lineCoverage\":1},{\"path\":\"$app/.build/checkouts/Dep/Dep.swift\",\"lineCoverage\":0.5}]}]}'"
  run_ios
  assert_rc 0 "iOS bin/test whose Xcode report lists a package's own file"
}

section_testbar() {
  local app
  committed_app
  printf 'raise SystemExit("a json.py in the app ran in bin/test")\n' >"$app/json.py"
  coverage_gap $'public func add(_ a: Int, _ b: Int) -> Int { a + b }\n\npublic func untested() -> Int { 1 }' \
    'FAIL: line coverage is under 100%'
}

section_measured_nothing() {
  local app stubs="$WORK/measured-nothing" swift
  committed_app
  swift="$(command -v swift)"
  saying "$stubs/swift" "if [ \"\$1\" = test ]; then" "  \"$swift\" \"\$@\" || exit" '  find .build -name default.profdata -delete' \
    '  exit 0' 'fi' "exec \"$swift\" \"\$@\""
  PATH="$stubs:$PATH" expect_fail leaf "test"
  said "bin/test: swift test left no coverage data to check" "test passed a swift test that wrote no coverage"
  rm -r "$app/Sources" "$app/Tests/AppTests/AddTests.swift"
  printf '%s\n' '// swift-tools-version: 6.0' 'import PackageDescription' '' 'let package = Package(' \
    '    name: "App",' '    targets: [.testTarget(name: "AppTests")]' ')' >"$app/Package.swift"
  printf '%s\n' 'import Testing' '' '@Test func checks() {' '    #expect(1 == 1)' '}' >"$app/Tests/AppTests/CheckTests.swift"
  expect_fail leaf "test"
  said "bin/test: llvm-cov measured no source" "test passed a run that measured no source"
}

section_test_plants() {
  local app
  committed_app
  swift_warning "test"
  printf 'public func loadTests() -> Int {\n  1\n}\n' >"$app/Sources/App/LoadTests.swift"
  expect_fail leaf "test"
  said "LoadTests.swift: 0%" "test let a source named like a test escape coverage"
  rm "$app/Sources/App/LoadTests.swift"
  cut_short xcrun '"llvm-cov export "*) kill -INT 0' "test"
  printf 'public protocol Greeter {\n  func greet() -> String\n}\n' >"$app/Sources/App/Greeter.swift"
  printf 'public func old() -> Int { 1 }\n' >"$app/Sources/App/Old.swift"
  git -C "$app" add -- Sources/App/Old.swift
  rm "$app/Sources/App/Old.swift"
  expect_ok leaf "test"
  said "$HELD_ONE" "test failed a declaration-only source or a source deleted from disk"
}

section_unlinked() {
  local app
  committed_app
  perl -0pi -e 's/^([ \t]*)(\.target\(name: "App"\),\n)/$1$2$1.target(name: "Tool"),\n/m' "$app/Package.swift"
  grep -q 'target(name: "Tool")' "$app/Package.swift" || die "ios untested target plant did not land"
  mkdir -p "$app/Sources/Tool"
  printf 'public func tool() -> Int { 1 }\n' >"$app/Sources/Tool/Tool.swift"
  expect_fail leaf "test"
  said "Sources/Tool: no coverage row" "test passed a target no test links"
  printf 'public protocol Tool {}\n' >"$app/Sources/Tool/Tool.swift"
  perl -pi -e 's/target\(name: "App"\)/target(name: "App", dependencies: ["Tool"])/' "$app/Package.swift"
  expect_ok leaf "test"
}

run_sections testbar measured_nothing test_plants unlinked
run_tests test_ios_bundles
