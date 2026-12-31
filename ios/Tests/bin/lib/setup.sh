#!/usr/bin/env bash

export REPO_IGNORE=.build/
export SOURCE=Sources/App/Add.swift
export LINT=Sources/App/Bad.swift LINT_FIND=AlwaysUseLowerCamelCase LINT_BODY='let Bad_Name = 1'

swift_warning() {
  local step="$1" file=Sources/App/Warned.swift body=$'public func warned() -> Int {\n  var unused = 1\n  return 2\n}'
  [ "$step" = build ] || file=Tests/AppTests/WarnedTests.swift body=$'import Testing\n\n@Test func warned() {\n  var unused = 1\n  #expect(true)\n}'
  printf '%s\n' "$body" >"${app:?}/$file"
  expect_fail leaf "$step"
  grep -qE "${file##*/}:[0-9]+:[0-9]+: .*initialization of variable 'unused' was never used" "${LAST_LOG}" ||
    die "ios $step let a compiler warning through"
  rm "$app/$file"
}

stale_pins() {
  local resolved="$app/$1" script="$2"
  cp "$resolved" "$WORK/resolved.keep"
  perl -pi -e 's/("revision"\s*:\s*")[0-9a-f]+/${1}0000000000000000000000000000000000000000/' "$resolved"
  expect_fail leaf "$script"
  said "not fetched at the versions Package.resolved pins" "$script passed package checkouts $1 does not pin"
  mv "$WORK/resolved.keep" "$resolved"
}

swift_dependency() {
  local dir="$1"
  mkdir -p "$dir/Sources/Dep"
  printf '%s\n' '// swift-tools-version: 6.0' 'import PackageDescription' '' 'let package = Package(' \
    '  name: "Dep",' '  products: [.library(name: "Dep", targets: ["Dep"])],' '  targets: [.target(name: "Dep")]' \
    ')' >"$dir/Package.swift"
  printf 'public func dep() -> Int {\n  var unused = 1\n  return 0\n}\n' >"$dir/Sources/Dep/Dep.swift"
  git -C "$dir" init -q -b main
  git -C "$dir" add -A
  git -C "$dir" -c user.email=dep@example.com -c user.name=dep commit -q -m dep
  git -C "$dir" tag 1.0.0
}

release_dependency() {
  git -C "$1" -c user.email=dep@example.com -c user.name=dep commit -q -am "dep $2"
  git -C "$1" tag "$2"
}
