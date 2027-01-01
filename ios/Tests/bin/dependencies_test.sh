#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_ios_dependencies_restore() {
  say "iOS bin/dependencies puts the resolved pins back when the resolve fails or is stopped"
  local app="$WORK/ios-deps" stubs="$WORK/ios-deps-stubs" resolved state how
  resolved="$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
  state="$app/.build/xcode-packages/workspace-state.json"
  mkdir -p "$(dirname "$resolved")" "$(dirname "$state")" "$stubs"
  give_bin ios "$app"
  cat >"$stubs/xcodebuild" <<'EOF'
#!/usr/bin/env bash
[ -z "${STOP_PARENT:-}" ] || kill -TERM "$PPID"
exit 1
EOF
  chmod +x "$stubs/xcodebuild"
  git init -q "$app"
  export CI=1
  for how in failed stopped; do
    printf 'pins\n' >"$resolved"
    printf 'state\n' >"$state"
    if [ "$how" = stopped ]; then
      run_log env STOP_PARENT=1 PATH="$stubs:$PATH" "$app/bin/dependencies"
    else
      run_log env PATH="$stubs:$PATH" "$app/bin/dependencies"
    fi
    [ "${LAST_RC}" -ne 0 ] || die "iOS bin/dependencies passed a resolve that $how"
    [ "$(cat "$resolved" 2>/dev/null)" = pins ] && [ "$(cat "$state" 2>/dev/null)" = state ] ||
      die "iOS bin/dependencies lost Package.resolved or workspace-state.json when the resolve $how"
  done
  rm "$resolved"
  PATH="$stubs:$PATH" says "the newest versions do not install together (above), so the packages are as they were" \
    "a resolve that failed" "$app/bin/dependencies"
  [ ! -e "$resolved" ] || die "iOS bin/dependencies left a Package.resolved a failed resolve made"
}

test_ios_nested_packages() {
  say "a root iOS app's package check leaves out a nested app's project"
  local repo swiftpm space
  repo="$(new_repo)"
  swiftpm="$repo/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm"
  mkdir -p "$swiftpm" "$repo/widget/Widget.xcodeproj" "$repo/.build/xcode-packages"
  : >"$repo/App.xcodeproj/project.pbxproj"
  printf '{ "pins": [], "version": 2 }\n' >"$swiftpm/Package.resolved"
  printf '{ "object": { "dependencies": [] } }\n' >"$repo/.build/xcode-packages/workspace-state.json"
  printf 'repositoryURL = "https://example.com/widgetdep.git";\n' >"$repo/widget/Widget.xcodeproj/project.pbxproj"
  add_app "$repo" ios
  printf 'widget\n' >>"$repo/.apps"
  expect_ok "$repo/bin/_root/dependencies" --check
  mkdir -p "$repo/App/Sub/Sub.xcodeproj"
  cp "$repo/widget/Widget.xcodeproj/project.pbxproj" "$repo/App/Sub/Sub.xcodeproj/project.pbxproj"
  mv "$repo/App.xcodeproj" "$repo/App/App.xcodeproj"
  add_app "$repo/App" ios
  says "packages: widgetdep is not in Package.resolved" "a project in a nested app's own subfolder" "$repo/App/bin/dependencies" --check
  repo="$(new_repo)"
  mkdir -p "$repo/App.xcworkspace" "$repo/App/App.xcodeproj" "$repo/Modules/Feature/Feature.xcodeproj"
  for space in App/App.xcodeproj Modules/Feature/Feature.xcodeproj; do
    printf 'isa = XCRemoteSwiftPackageReference;\nrepositoryURL = "https://example.com/appdep.git";\n' \
      >"$repo/$space/project.pbxproj"
  done
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version = "1.0">\n%s\n</Workspace>\n' \
    '<FileRef location = "group:Modules/Feature/Feature.xcodeproj"></FileRef>' >"$repo/App.xcworkspace/contents.xcworkspacedata"
  add_app "$repo" ios
  says "packages: Swift packages are not fetched; run bin/dependencies" "a workspace whose project names a package" \
    "$repo/bin/_root/dependencies" --check
  swiftpm="$repo/App.xcworkspace/xcshareddata/swiftpm"
  mkdir -p "$swiftpm" "$repo/.build/xcode-packages"
  printf '{ "pins": [{ "identity": "appdep", "state": { "revision": "abc" } }], "version": 2 }\n' >"$swiftpm/Package.resolved"
  printf '{ "object": { "dependencies": [{ "packageRef": { "identity": "appdep" }, "state": { "checkoutState": { "revision": "abc" } } }] } }\n' \
    >"$repo/.build/xcode-packages/workspace-state.json"
  expect_ok "$repo/bin/_root/dependencies" --check
}

test_swift_newest() {
  say "Swift packages move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/phone" name
  git init -q "$app"
  mkdir -p "$app/Sources/App"
  for name in Major Held Same; do
    swift_dependency "$WORK/newest-$name"
    git -C "$WORK/newest-$name" tag 1.2.0
    [ "$name" = Same ] || git -C "$WORK/newest-$name" tag 2.0.0
  done
  printf 'public let one = 1\n' >"$app/Sources/App/App.swift"
  cat >"$app/Package.swift" <<EOF
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "App",
  dependencies: [
    .package(url: "file://$WORK/newest-Major", from: "1.0.0"),
    .package(url: "file://$WORK/newest-Held", from: "1.0.0"),
    .package(url: "file://$WORK/newest-Same", from: "1.0.0"),
  ],
  targets: [.target(name: "App")]
)
EOF
  give_bin ios "$app"
  expect_ok env CI=1 HELD=newest-held "$app/bin/dependencies"
  ranges_match "$app/Package.swift" 'newest-Major", from: "2\.0\.0"' \
    'newest-Held", from: "1\.0\.0"' 'newest-Same", from: "1\.0\.0"'
  cp "$app/Package.resolved" "$WORK/lock.keep"
  git -C "$WORK/newest-Same" -c user.email=dep@example.com -c user.name=dep commit -q --allow-empty -m newer
  git -C "$WORK/newest-Same" tag 1.3.0
  rm -rf "$app/.build"
  expect_ok env CI=1 "$app/bin/dependencies" --locked
  expect_ok "$app/bin/dependencies" --check
  cmp -s "$app/Package.resolved" "$WORK/lock.keep" || die "bin/dependencies --locked changed Package.resolved"
  perl -pi -e 's/("revision"\s*:\s*")[0-9a-f]+/${1}0000000000000000000000000000000000000000/' "$app/Package.resolved"
  expect_fail env CI=1 "$app/bin/dependencies" --locked
}

test_ios_audit() {
  say "iOS bin/dependencies --audit says no tool audits Swift packages"
  git init -q "$WORK/phone"
  give_bin ios "$WORK/phone"
  expect_ok "$WORK/phone/bin/dependencies" --audit
  assert_eq "$(cat "${LAST_LOG}")" "bin/dependencies: no tool audits Swift packages" "what the audit said"
}

run_tests test_ios_dependencies_restore test_ios_nested_packages test_swift_newest test_ios_audit
