#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate seeds xcode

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
  mac_only test_xcode_targets || return 0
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

xcode_app() {
  local stubs="$WORK/xcodebuild-stub" real
  calls="$WORK/xcodebuild-calls"
  real="$(command -v xcodebuild)"
  mkdir -p "$stubs"
  cat >"$stubs/xcodebuild" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$calls"
exec "$real" "\$@"
EOF
  chmod +x "$stubs/xcodebuild"
  PATH="$stubs:$PATH"
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/$lang"
  copy_bin "$repo"
  swift_dependency "$WORK/Dep"
  seed_xcode "$app" "file://$WORK/Dep"
  add_app "$app" "$lang"
}

section_xcode() {
  local repo app calls leaked
  xcode_app
  expect_fail leaf "$app" "$lang" build
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "ios built an Xcode project without its packages"
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --fix
  mv "$app/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme" "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "xcode app"
  in_run "$WORK/xcode-tmp" expect_ok leaf "$app" "$lang" ci
  leaked="$(scripts_left "$WORK/xcode-tmp")"
  [ -z "$leaked" ] || die "ios ci left temp files: $leaked"
  grep -q -- "-showdestinations .*xcode-test" "$calls" ||
    die "ios test looked up its destination in the build step's derived data, which the build step holds"
  swift_warning "$app" build
  printf 'public func untested() -> Int {\n  1\n}\n' >"$app/Sources/App/Untested.swift"
  expect_fail leaf "$app" "$lang" test
  grep -q "FAIL: line coverage is under 100%" "${LAST_LOG}" || die "ios passed an Xcode project source below its coverage bar"
  grep -q "Untested.swift: 0%" "${LAST_LOG}" || die "ios did not name the Xcode project source below its coverage bar"
  expect_fail leaf "$(cd "$app" && pwd -P)" "$lang" test
  grep -q "Untested.swift: 0%" "${LAST_LOG}" || die "ios matched no coverage row for an app reached by its real path"
  rm "$app/Sources/App/Untested.swift"
  swift_warning "$app" test
}

section_xcode_packages() {
  local repo app calls
  xcode_app
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --fix
  printf '\n' >>"$WORK/Dep/Package.swift"
  git -C "$WORK/Dep" -c user.email=dep@example.com -c user.name=dep commit -q -am "dep 2.0.0"
  git -C "$WORK/Dep" tag 2.0.0
  expect_ok leaf "$app" "$lang" dependencies
  grep -q '"version" : "2.0.0"' "$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" ||
    die "ios dependencies left an Xcode project's package on an older version"
  grep -qF 'requirement = {kind = upToNextMajorVersion; minimumVersion = 2.0.0; }' "$app/App.xcodeproj/project.pbxproj" ||
    die "ios dependencies left an Xcode project asking for its package's older version"
  stale_pins "$app" "$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" lint
  cp "$app/App.xcodeproj/project.pbxproj" "$WORK/pbxproj.pinned"
  perl -pi -e 's|(repositoryURL = ")[^"]*(";)|${1}https://example.com/acme/Other.git$2|' "$app/App.xcodeproj/project.pbxproj"
  expect_fail leaf "$app" "$lang" lint
  grep -q "packages: other is not in Package.resolved" "${LAST_LOG}" ||
    die "ios passed an Xcode package reference Package.resolved does not pin"
  perl -pi -e 's|(repositoryURL = ")[^"]*(";)|${1}file:///nonexistent/Gone$2|' "$app/App.xcodeproj/project.pbxproj"
  expect_fail leaf "$app" "$lang" dependencies
  [ -f "$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" ] ||
    die "ios dependencies lost Package.resolved when resolving failed"
  mv "$WORK/pbxproj.pinned" "$app/App.xcodeproj/project.pbxproj"
  expect_ok leaf "$app" "$lang" lint
  mkdir -p "$app/App.xcworkspace"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<Workspace version = "1.0">' \
    '   <FileRef location = "group:App.xcodeproj"></FileRef>' '</Workspace>' >"$app/App.xcworkspace/contents.xcworkspacedata"
  expect_ok leaf "$app" "$lang" dependencies
  grep -q '"version" : "2.0.0"' "$app/App.xcworkspace/xcshareddata/swiftpm/Package.resolved" ||
    die "ios dependencies did not resolve an Xcode workspace's packages"
  stale_pins "$app" "$app/App.xcworkspace/xcshareddata/swiftpm/Package.resolved" lint
}

section_xcode_schemes() {
  local repo app calls bare setting
  xcode_app
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --fix
  mv "$app/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme" "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme"
  cp "$app/App.xcodeproj/project.pbxproj" "$WORK/pbxproj.keep"
  for setting in SWIFT GCC; do
    cp "$WORK/pbxproj.keep" "$app/App.xcodeproj/project.pbxproj"
    perl -pi -e "s/ ${setting}_TREAT_WARNINGS_AS_ERRORS = YES;//g" "$app/App.xcodeproj/project.pbxproj"
    expect_fail leaf "$app" "$lang" build
    grep -q "bin/build: AppTests does not set SWIFT_TREAT_WARNINGS_AS_ERRORS" "${LAST_LOG}" ||
      die "ios let an Xcode project build without ${setting}_TREAT_WARNINGS_AS_ERRORS"
  done
  perl -pe 's/^(\s*)0A0000000000000000000008( = .*? name = )App(;.*)productReference = \w+;(.*)/$&\n${1}0B0000000000000000000008${2}Extra$3$4/;
    s/ targets = \(/$&0B0000000000000000000008, /' "$WORK/pbxproj.keep" >"$app/App.xcodeproj/project.pbxproj"
  expect_fail leaf "$app" "$lang" build
  grep -qxF "bin/build: no shared scheme builds or tests the target Extra; add it to one" "${LAST_LOG}" ||
    die "ios let an Xcode target no scheme builds through"
  bare="$(grep -v -e '-derivedDataPath' -e '^-version$' "$calls" || true)"
  [ -z "$bare" ] || die "ios ran xcodebuild with no build folder: $bare"
}

language_sections ios xcode xcode_packages xcode_schemes
run_tests test_xcode_targets
