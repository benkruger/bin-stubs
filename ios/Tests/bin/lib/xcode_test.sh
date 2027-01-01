#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps gate xcode_app

RESOLVED=xcshareddata/swiftpm/Package.resolved

scheme_and_left_out() {
  xcode_container
  printf "%s:" "${XCODE_ARGS[3]}"
  xcode_left_out
}

xcode_answers() {
  export -f scheme_and_left_out
  helper_probe "$1" ios/bin/lib/xcode.sh scheme_and_left_out | tr '\n' ' '
}

plain_scheme() {
  mkdir -p "$1/xcshareddata/xcschemes"
  printf '<BuildableReference BlueprintName = "%s"></BuildableReference>\n%s\n' "$3" "${4:-}" \
    >"$1/xcshareddata/xcschemes/$2.xcscheme"
}

test_xcode_targets() {
  say "an Xcode app runs its only shared scheme, or the one named after it, and names each target no scheme reaches"
  local app="$WORK/targets"
  mkdir -p "$app/App.xcworkspace" "$app/App.xcodeproj" "$app/Kit/Kit.xcodeproj"
  printf '%s\n' '<Workspace>' '<FileRef location = "group:App.xcodeproj"></FileRef>' \
    '<FileRef location = "group:Kit/Kit.xcodeproj"></FileRef>' '</Workspace>' >"$app/App.xcworkspace/contents.xcworkspacedata"
  printf '%s\n' '{ objects = {' \
    'a = { isa = PBXNativeTarget; name = App; dependencies = (d1, d2); buildPhases = (p); };' \
    'd1 = { isa = PBXTargetDependency; target = w; };' \
    'd2 = { isa = PBXTargetDependency; targetProxy = x; };' \
    'x = { isa = PBXContainerItemProxy; remoteInfo = KitTool; };' \
    'p = { isa = PBXFrameworksBuildPhase; files = (f, g); };' \
    'f = { isa = PBXBuildFile; fileRef = r; };' 'g = { isa = PBXBuildFile; productRef = q; };' \
    'r = { isa = PBXFileReference; path = Kit.framework; };' \
    'w = { isa = PBXNativeTarget; name = Widget; };' \
    't = { isa = PBXNativeTarget; name = AppTests; };' \
    'l = { isa = PBXNativeTarget; name = Lost; }; }; }' >"$app/App.xcodeproj/project.pbxproj"
  printf '%s\n' '{ objects = { k = { isa = PBXNativeTarget; name = Kit; productReference = o; };' \
    'o = { isa = PBXFileReference; path = Kit.framework; }; z = { isa = PBXNativeTarget; name = KitTool; };' \
    'y = { isa = PBXNativeTarget; name = KitLost; }; }; }' >"$app/Kit/Kit.xcodeproj/project.pbxproj"
  assert_eq "$(xcode_answers "$app")" "App:" "an app with no shared scheme"
  printf '{ "testTargets": [{ "target": { "name": "AppTests" } }] }\n' >"$app/All.xctestplan"
  plain_scheme "$app/App.xcodeproj" Main App '<TestPlanReference reference = "container:All.xctestplan"></TestPlanReference>'
  assert_eq "$(xcode_answers "$app")" "Main:Lost KitLost " "an app whose one scheme has another name"
  plain_scheme "$app/Kit/Kit.xcodeproj" KitLost KitLost
  plain_scheme "$app/App.xcworkspace" App Lost
  assert_eq "$(xcode_answers "$app")" "App:" "an app with a scheme for every target"
}

test_no_destination() {
  say "a scheme with nowhere to run is named"
  local stubs="$WORK/stubs"
  saying "$stubs/xcodebuild" 'printf "%s\n" "Ineligible destinations for the \"App\" scheme:" "{ platform:macOS, id:00-11, name:My Mac }"'
  PATH="$stubs:$PATH" says "xcodebuild lists no iOS Simulator or Mac to run App on" "a scheme with no destination" \
    bash -c '. "$1"; XCODE_ARGS=(-project App.xcodeproj -scheme App); xcode_destination "$2"' _ \
    "$BIN_STUBS/ios/bin/lib/xcode.sh" "$WORK"
}

xcode_app() {
  local stubs="$WORK/xcodebuild-stub"
  calls="$WORK/xcodebuild-calls"
  saying "$stubs/xcodebuild" "printf '%s\\n' \"\$*\" >>\"$calls\"" "exec \"$(command -v xcodebuild)\" \"\$@\""
  PATH="$stubs:$PATH"
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/$lang"
  swift_dependency "$WORK/Dep"
  seed_xcode "$app" "file://$WORK/Dep"
  add_app "$app" "$lang"
  project="$app/App.xcodeproj/project.pbxproj"
}

fetch_packages() {
  expect_ok leaf dependencies
  expect_ok leaf format --fix
  mv "$app/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme" "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme"
}

section_xcode() {
  local repo app calls project leaked
  xcode_app
  expect_fail leaf build
  said "run bin/dependencies" "build ran an Xcode project without its packages"
  fetch_packages
  save_all "xcode app"
  in_run "$WORK/xcode-tmp" expect_ok leaf ci
  leaked="$(scripts_left "$WORK/xcode-tmp")"
  [ -z "$leaked" ] || die "ios ci left temp files: $leaked"
  grep -q -- "-showdestinations .*xcode-test" "$calls" ||
    die "ios test looked up its destination in the build step's derived data, which the build step holds"
  swift_warning build
  printf 'public func untested() -> Int {\n  1\n}\n' >"$app/Sources/App/Untested.swift"
  expect_fail leaf "test"
  said "FAIL: line coverage is under 100%" "test passed an Xcode project source below its coverage bar"
  said "Untested.swift: 0%" "test did not name the Xcode project source below its coverage bar"
  app="$(cd "$app" && pwd -P)"
  expect_fail leaf "test"
  said "Untested.swift: 0%" "test matched no coverage row for an app reached by its real path"
  rm "$app/Sources/App/Untested.swift"
  swift_warning "test"
}

section_xcode_packages() {
  local repo app calls project resolved
  xcode_app
  fetch_packages
  resolved="App.xcodeproj/project.xcworkspace/$RESOLVED"
  printf '\n' >>"$WORK/Dep/Package.swift"
  release_dependency "$WORK/Dep" 2.0.0
  expect_ok leaf dependencies
  grep -q '"version" : "2.0.0"' "$app/$resolved" || die "ios dependencies left an Xcode project's package on an older version"
  grep -qF 'requirement = {kind = upToNextMajorVersion; minimumVersion = 2.0.0; }' "$project" ||
    die "ios dependencies left an Xcode project asking for its package's older version"
  cp "$app/$resolved" "$WORK/locked.keep"
  rm -rf "$app/.build"
  expect_ok leaf dependencies --locked
  expect_ok leaf dependencies --check
  cmp -s "$app/$resolved" "$WORK/locked.keep" || die "ios dependencies --locked changed Package.resolved"
  stale_pins "$resolved" lint
  cp "$project" "$WORK/pbxproj.pinned"
  perl -pi -e 's|(repositoryURL = ")[^"]*(";)|${1}https://example.com/acme/Other.git$2|' "$project"
  expect_fail leaf lint
  said "packages: other is not in Package.resolved" "lint passed an Xcode package reference Package.resolved does not pin"
  perl -pi -e 's|(repositoryURL = ")[^"]*(";)|${1}file:///nonexistent/Gone$2|' "$project"
  expect_fail leaf dependencies
  [ -f "$app/$resolved" ] || die "ios dependencies lost Package.resolved when resolving failed"
  mv "$WORK/pbxproj.pinned" "$project"
  expect_ok leaf lint
  mkdir -p "$app/App.xcworkspace"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<Workspace version = "1.0">' \
    '   <FileRef location = "group:App.xcodeproj"></FileRef>' '</Workspace>' >"$app/App.xcworkspace/contents.xcworkspacedata"
  expect_ok leaf dependencies
  grep -q '"version" : "2.0.0"' "$app/App.xcworkspace/$RESOLVED" ||
    die "ios dependencies did not resolve an Xcode workspace's packages"
  stale_pins "App.xcworkspace/$RESOLVED" lint
}

section_xcode_schemes() {
  local repo app calls project bare setting
  xcode_app
  fetch_packages
  cp "$project" "$WORK/pbxproj.keep"
  for setting in SWIFT GCC; do
    cp "$WORK/pbxproj.keep" "$project"
    perl -pi -e "s/ ${setting}_TREAT_WARNINGS_AS_ERRORS = YES;//g" "$project"
    expect_fail leaf build
    said "bin/build: AppTests does not set SWIFT_TREAT_WARNINGS_AS_ERRORS" \
      "build passed an Xcode project without ${setting}_TREAT_WARNINGS_AS_ERRORS"
  done
  perl -pe 's/^(\s*)0A0000000000000000000008( = .*? name = )App(;.*)productReference = \w+;(.*)/$&\n${1}0B0000000000000000000008${2}Extra$3$4/;
    s/ targets = \(/$&0B0000000000000000000008, /' "$WORK/pbxproj.keep" >"$project"
  expect_fail leaf build
  said "bin/build: no shared scheme builds or tests the target Extra; add it to one" "build passed an Xcode target no scheme builds"
  bare="$(grep -v -e '-derivedDataPath' -e '^-version$' "$calls" || true)"
  [ -z "$bare" ] || die "ios ran xcodebuild with no build folder: $bare"
}

run_sections xcode xcode_packages xcode_schemes
run_tests test_xcode_targets test_no_destination
