#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases test_plants

test_ios_bundles() {
  mac_only test_ios_bundles || return 0
  say "iOS's bin/test measures every test bundle, and fails when it cannot read the coverage"
  local app="$WORK/bundle-app" stubs="$WORK/bundle-tools" calls="$WORK/bundle-calls" name
  mkdir -p "$app/Sources/App"
  git init -q "$app"
  app="$(cd "$app" && pwd -P)"
  run_ios() { run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_ios/test" "$@"; }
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
  run_ios --filter One -- Sources
  grep -qE "^swift test .* --filter One -- Sources$" "${LAST_LOG}" || die "iOS bin/test dropped what follows --"
  saying "$stubs/xcrun" 'exit 1'
  run_ios
  assert_rc 1 "iOS bin/test whose llvm-cov fails"
  grep -qxF "bin/test: llvm-cov could not export the coverage" "${LAST_LOG}" || die "iOS bin/test did not say the coverage was not read"
  mkdir "$app/App.xcodeproj"
  saying "$stubs/xcodebuild" 'echo "{ platform:macOS, arch:arm64, id:00-11, name:My Mac }"'
  saying "$stubs/xcrun" "echo '{\"targets\":[{\"name\":\"App.app\",\"files\":[{\"path\":\"$app/Sources/App/One.swift\",\"lineCoverage\":1},{\"path\":\"$app/.build/checkouts/Dep/Dep.swift\",\"lineCoverage\":0.5}]}]}'"
  run_ios
  assert_rc 0 "iOS bin/test whose Xcode report lists a package's own file"
}

language_sections ios testbar test_plants
run_tests test_ios_bundles
