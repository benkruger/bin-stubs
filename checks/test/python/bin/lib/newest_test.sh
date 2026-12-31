#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate xcode

change_ranges() { sed 's/one/two/' "$1"; }

test_newest_fails() {
  say "bin/dependencies puts back the manifests and the lockfile when the newest versions do not install"
  local app="$WORK/app" had
  mkdir "$app"
  export -f change_ranges
  for had in "" old; do
    printf 'one\n' >"$app/manifest"
    [ -z "$had" ] || printf 'old\n' >"$app/lock"
    expect_fail helper_probe "$app" python/bin/lib/newest.sh newest lock manifest bash -c 'cat manifest; echo new >lock; exit 1'
    grep -qx two "${LAST_LOG}" || die "the install did not see the newest ranges"
    grep -q "the newest versions do not install together (above), so manifest is as it was" "${LAST_LOG}" ||
      die "a failed move to the newest versions did not say so"
    assert_eq "$(cat "$app/manifest")" one "the manifest after a failed move"
    assert_eq "$(cat "$app/lock" 2>/dev/null)" "$had" "the lockfile after a failed move"
  done
}

ranges_match() {
  local file="$1" pattern
  shift
  for pattern in "$@"; do
    grep -qE -- "$pattern" "$file" || die "${file##*/} has no line like $pattern: $(cat "$file")"
  done
}

test_python_newest() {
  say "Python packages move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/api"
  git init -q "$app"
  cat >"$app/pyproject.toml" <<'EOF'
[project]
name = "api"
version = "0.1.0"
requires-python = ">=3.12"
dependencies = [
  "packaging==23.0",
  "idna<3",
  "attrs>=20",
]

[dependency-groups]
dev = ["iniconfig==1.1.1"]
EOF
  give_bin python "$app"
  expect_ok env CI=1 HELD=idna "$app/bin/dependencies"
  ranges_match "$app/pyproject.toml" '"packaging>=(2[4-9]|[3-9][0-9])' '"idna<3"' '"attrs>=20"' \
    '"iniconfig>=([2-9]|[1-9][0-9])'
}

test_rust_newest() {
  say "crates move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/api"
  git init -q "$app"
  mkdir -p "$app/src" "$app/kit/src"
  : >"$app/src/lib.rs"
  : >"$app/kit/src/lib.rs"
  cat >"$app/Cargo.toml" <<'EOF'
[package]
name = "api"
version = "0.1.0"
edition = "2021"

[workspace]
members = ["kit"]

[workspace.dependencies]
fastrand = "1.9"

[dependencies]
itoa = "0.4"
cfg-if = "=1.0.0"
base = { package = "base64", version = "0.13", default-features = false }
kit = { path = "kit", version = "0.1.0" }
memchr = "2"
ppv-lite86 = "0"
fastrand = { workspace = true }

[target.'cfg(unix)'.dependencies]
http = "0.2"
EOF
  printf '[package]\nname = "kit"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nryu = ">=0.2, <1"\n' >"$app/kit/Cargo.toml"
  give_bin rust "$app"
  expect_ok env CI=1 HELD=itoa "$app/bin/dependencies"
  ranges_match "$app/Cargo.toml" '^fastrand = "([2-9]|[1-9][0-9])\.' '^itoa = "0\.4"' '^cfg-if = "[1-9]' \
    'package = "base64", version = "(0\.(1[4-9]|[2-9][0-9])|[1-9])' 'path = "kit", version = "0\.1\.0"' '^memchr = "2"' '^ppv-lite86 = "0"' \
    '^http = "[1-9]'
  ranges_match "$app/kit/Cargo.toml" '^ryu = "[1-9]'
}

test_gem_newest() {
  say "gems move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/shop"
  git init -q "$app"
  cat >"$app/Gemfile" <<'EOF'
# frozen_string_literal: true

source 'https://rubygems.org'

gem 'base64', require: false
gem 'mustermann', '~> 1.0'
gem 'rack', '2.2.0'
gem 'rake', '12.3.3'
gem 'tilt', '>= 1.0'
gem "thor", "< 1.2", require: false
gem 'tzinfo', '~> 2.0'
EOF
  give_bin rails "$app"
  expect_ok env CI=1 HELD=rake BUNDLE_PATH="$WORK/gems" "$app/bin/dependencies"
  ranges_match "$app/Gemfile" "^gem 'base64', require: false" "^gem 'mustermann', '~> ([2-9]|[1-9][0-9])\." \
    "^gem 'rack', '~> ([3-9]|[1-9][0-9])\." "^gem 'rake', '12\.3\.3'" "^gem 'tilt', '>= 1\.0'" \
    '^gem "thor", "~> [0-9.]+", require: false' "^gem 'tzinfo', '~> "
  ranges_match "$app/Gemfile.lock" '^    rake \(12\.3\.3\)'
}

test_swift_newest() {
  mac_only test_swift_newest || return 0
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
}

toml_kinds() {
  perl -e 'require shift; print join(" ", map { "$_->{path}[0]=$_->{type}" } toml_file(shift)), "\n"' \
    "$BIN_STUBS/python/bin/lib/toml.pl" "$1"
}

test_toml_forms() {
  say "the TOML reader reads every kind of key and value, and refuses a line with no key or a version with no quotes"
  local file="$WORK/a.toml"
  printf '%s\n' "'a' = '''x'''" '"b" = 1.5' 'c = true' 'd = """' 'x' '"""' >"$file"
  assert_eq "$(toml_kinds "$file")" "a=string b=float c=bool d=string" "the kinds in a TOML file"
  printf '= 1\n' >"$file"
  expect_fail toml_kinds "$file"
  grep -q "line 1: no key" "${LAST_LOG}" || die "the TOML reader did not name the line with no key"
  printf 'version = 1.0.0\n' >"$file"
  expect_fail toml_kinds "$file"
  grep -q "line 1: no value" "${LAST_LOG}" || die "the TOML reader did not name the line with an unquoted version"
}

run_tests test_newest_fails test_python_newest test_rust_newest test_gem_newest test_swift_newest test_toml_forms
