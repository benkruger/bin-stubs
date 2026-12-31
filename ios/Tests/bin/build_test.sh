#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

section_build_plants() {
  local app
  committed_app
  swift_warning build
  perl -0pi -e 's/^([ \t]*)(\.target\(name: "App"\),\n)/$1$2$1.target(name: "CLib"),\n/m' "$app/Package.swift"
  mkdir -p "$app/Sources/CLib/include"
  printf 'int clib(int x);\n' >"$app/Sources/CLib/include/clib.h"
  printf '#include "clib.h"\n\n#warning "unfinished"\n\nint clib(int x) {\n  return x;\n}\n' >"$app/Sources/CLib/clib.c"
  expect_fail leaf build
  grep -q "clib.c:3:2: .*-Werror,-W#warnings" "${LAST_LOG}" || die "ios let a C warning through a Swift package build"
  put_back
  perl -pi -e 's/target\(name: "App"\)/target(name: "App", swiftSettings: [.treatAllWarnings(as: .warning)])/; s/(swift-tools-version: ).*/${1}6.2/' \
    "$app/Package.swift"
  expect_fail leaf build
  said "bin/build: App sets treatAllWarnings(as: .warning) in Package.swift, which lets a warning pass; remove it" \
    "build passed a package that lets warnings pass"
  put_back
  perl -pi -e 's/target\(name: "App"\)/target(name: "App", swiftSettings: [.define("KEPT")])/' "$app/Package.swift"
  expect_ok leaf build
}

section_remote_packages() {
  local app dep="$WORK/SwiftDep" form
  committed_app
  swift_dependency "$dep"
  perl -0pi -e "s|( *name: \"App\",\n)|\$1  dependencies: [.package(url: \"file://$dep\", from: \"1.0.0\")],\n|" "$app/Package.swift"
  grep -q 'dependencies: \[.package(url:' "$app/Package.swift" || die "ios dependency plant did not land"
  cp "$app/Package.swift" "$WORK/package.oneline"
  for form in 'url: ' '\n        url: ' 'name: "SwiftDep", url: '; do
    cp "$WORK/package.oneline" "$app/Package.swift"
    perl -0pi -e "s|\\.package\\(url: |.package($form|" "$app/Package.swift"
    expect_fail leaf build
    said "Package.resolved is missing" "build missed a remote package that was never resolved, written as .package($form"
  done
  mv "$WORK/package.oneline" "$app/Package.swift"
  expect_ok leaf dependencies
  stale_pins Package.resolved build
  cp "$app/Package.swift" "$WORK/package.pinned"
  perl -0pi -e 's|(\.package\(url: "file://[^"]*SwiftDep", from: "1\.0\.0"\))|$1, .package(url: "https://example.com/acme/Other.git", from: "1.0.0")|' \
    "$app/Package.swift"
  expect_fail leaf build
  said "packages: other is not in Package.resolved" "build passed a package Package.resolved does not pin"
  mv "$WORK/package.pinned" "$app/Package.swift"
  printf 'public func dep() -> Int { 1 }\n' >"$dep/Sources/Dep/Dep.swift"
  release_dependency "$dep" 1.1.0
  perl -pi -e 's/from: "1\.0\.0"/from: "1.1.0"/' "$app/Package.swift"
  expect_fail leaf build
  grep -qi "resolved file" "${LAST_LOG}" || die "ios resolved packages itself during a build"
}

run_sections build_plants remote_packages
