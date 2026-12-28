#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language language_cases toolchain

test_ios_nested_packages() {
  say "a root iOS app's package check leaves out a nested app's project"
  local repo swiftpm
  repo="$(new_repo)"
  swiftpm="$repo/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm"
  mkdir -p "$swiftpm" "$repo/widget/Widget.xcodeproj" "$repo/.build/xcode-packages"
  : >"$repo/App.xcodeproj/project.pbxproj"
  printf '{ "pins": [], "version": 2 }\n' >"$swiftpm/Package.resolved"
  printf '{ "object": { "dependencies": [] } }\n' >"$repo/.build/xcode-packages/workspace-state.json"
  printf 'repositoryURL = "https://example.com/widgetdep.git";\n' >"$repo/widget/Widget.xcodeproj/project.pbxproj"
  (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo"
  ) || die "a root iOS app's package check read a nested app's project"
  mkdir -p "$repo/App/Sub/Sub.xcodeproj"
  cp "$repo/widget/Widget.xcodeproj/project.pbxproj" "$repo/App/Sub/Sub.xcodeproj/project.pbxproj"
  mv "$repo/App.xcodeproj" "$repo/App/App.xcodeproj"
  if (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo/App"
  ) 2>/dev/null; then
    die "a nested iOS app's package check skipped a project in its own subfolder"
  fi
  repo="$(new_repo)"
  mkdir -p "$repo/App.xcworkspace" "$repo/App/App.xcodeproj" "$repo/Modules/Feature/Feature.xcodeproj"
  for space in App/App.xcodeproj Modules/Feature/Feature.xcodeproj; do
    printf 'isa = XCRemoteSwiftPackageReference;\nrepositoryURL = "https://example.com/appdep.git";\n' \
      >"$repo/$space/project.pbxproj"
  done
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version = "1.0">\n%s\n</Workspace>\n' \
    '<FileRef location = "group:Modules/Feature/Feature.xcodeproj"></FileRef>' >"$repo/App.xcworkspace/contents.xcworkspacedata"
  if (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo"
  ) 2>/dev/null; then
    die "a root iOS workspace's package check skipped the project it names"
  fi
  swiftpm="$repo/App.xcworkspace/xcshareddata/swiftpm"
  mkdir -p "$swiftpm" "$repo/.build/xcode-packages"
  printf '{ "pins": [{ "identity": "appdep", "state": { "revision": "abc" } }], "version": 2 }\n' >"$swiftpm/Package.resolved"
  printf '{ "object": { "dependencies": [{ "packageRef": { "identity": "appdep" }, "state": { "checkoutState": { "revision": "abc" } } }] } }\n' \
    >"$repo/.build/xcode-packages/workspace-state.json"
  (
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    packages_check "$repo"
  ) || die "a root iOS workspace's package check failed projects whose packages are pinned and fetched"
}

test_ios_version() {
  say "iOS's toolchain check keeps the active Xcode's version, so an update counts as a rebuild"
  local stubs="$WORK/xcode-version" app="$WORK/xcode-app"
  mkdir -p "$stubs" "$app"
  printf '26.1\n' >"$app/.xcode-version"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "Xcode 26.1.1\nBuild version 17B100\n"' >"$stubs/xcodebuild"
  chmod +x "$stubs/xcodebuild"
  assert_eq "$(
    PATH="$stubs:$PATH"
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    toolchain_check "$app"
    printf '%s\n' "${TOOLCHAIN_VERSION:-}"
  )" $'Xcode 26.1.1\nBuild version 17B100' "the Xcode version kept"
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
  PATH="$stubs:$PATH" says "xcodebuild lists no iOS Simulator or Mac to run App on" "a scheme with no destination" \
    bash -c '. "$1"; XCODE_ARGS=(-project App.xcodeproj -scheme App); xcode_destination "$2"' _ \
    "$BIN_STUBS/bin/_ios/lib/xcode.sh" "$app"
}

test_ios_checked_once() { checked_once ios; }

language_sections ios toolchain
run_tests test_ios_nested_packages test_ios_checked_once test_ios_version test_ios_toolchain_missing
