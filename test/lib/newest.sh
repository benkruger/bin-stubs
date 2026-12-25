#!/usr/bin/env bash

hold_back() {
  local repo="$1" name="$2"
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "pins=$name" "revisit=$(date +%F)" >"$repo/checks/$name"
  chmod +x "$repo/checks/$name"
}

in_newest() {
  (
    cd "$1" || exit
    shift
    # shellcheck source=../../bin/lib/newest.sh
    . "$BIN_STUBS/bin/lib/newest.sh"
    "$@"
  )
}

ranges_of() {
  jq -r '[.dependencies, .devDependencies] | map(objects | to_entries[])[] | "\(.key) \(.value)"' "$1" | paste -sd , -
}

test_npm_newest() {
  say "npm packages move past their ranges to their newest version, but for one a check holds back"
  local repo app before after
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/web"
  mkdir -p "$app/packages/kit"
  hold_back "$repo" left-pad
  cat >"$app/package.json" <<'EOF'
{
  "name": "web",
  "workspaces": ["packages/*"],
  "dependencies": {
    "@web/kit": "1.0.0",
    "isarray": "~2.0.0",
    "left-pad": "1.0.0",
    "ms": ">=1.0.0 <3.0.0",
    "nanoid": "^3.0.0",
    "once": "latest",
    "wrappy": "1",
    "yallist": ">=3.0.0"
  }
}
EOF
  printf '{ "name": "@web/kit", "version": "1.0.0", "devDependencies": { "nanoid": "~3.1.0" } }\n' \
    >"$app/packages/kit/package.json"
  before="$(cat "$app/package.json" "$app/packages/kit/package.json")"
  expect_fail in_newest "$app" npm_newest bash -c 'touch package-lock.json; exit 1'
  grep -q "the newest versions do not install together (above), so package.json is as it was" "${LAST_LOG}" ||
    die "a failed move to the newest versions did not say so"
  assert_eq "$(cat "$app/package.json" "$app/packages/kit/package.json")" "$before" "package.json after the newest versions did not install"
  [ ! -e "$app/package-lock.json" ] || die "a failed move to the newest versions left a lockfile behind"
  expect_ok in_newest "$app" npm_newest npm update
  after="$(ranges_of "$app/package.json")"
  [[ "$after" =~ ^@web/kit\ 1\.0\.0,isarray\ ~2\.0\.0,left-pad\ 1\.0\.0,ms\ \^[0-9.]+,nanoid\ \^([0-9]+)\.[0-9.]+,once\ latest,wrappy\ 1,yallist\ \>=3\.0\.0$ ]] ||
    die "npm packages did not move to their newest version: $after"
  [ "${BASH_REMATCH[1]}" -gt 3 ] || die "nanoid stayed on its old major version: $after"
  [[ "$(ranges_of "$app/packages/kit/package.json")" == "nanoid ^${BASH_REMATCH[1]}."* ]] ||
    die "a workspace member's package did not move to its newest version"
  assert_eq "$(jq -r .version "$app/node_modules/left-pad/package.json")" 1.0.0 "the package a check holds back"
  (cd "$app" && npm pkg set "dependencies.ms=$(jq -r .version node_modules/ms/package.json)")
  npm_config_registry=http://127.0.0.1:1 npm_config_fetch_retries=0 expect_fail in_newest "$app" npm_newest true
  grep -q "ECONNREFUSED" "${LAST_LOG}" || die "a registry that does not answer was not named"
  expect_ok in_newest "$app" npm_newest npm update
  assert_eq "$(ranges_of "$app/package.json")" "$after" "package.json when one package is held at its newest version"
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
  local repo app
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/api"
  mkdir -p "$app"
  hold_back "$repo" idna
  cat >"$app/pyproject.toml" <<'EOF'
[project]
name = "api"
version = "0.1.0"
requires-python = ">=3.12"
dependencies = [
  "packaging==23.0",
  "idna<3",
  "attrs>=20",
  "markdown-it-py[linkify]>=2,<3; python_version > '3'",
]

[dependency-groups]
dev = ["iniconfig~=1.1"]
EOF
  expect_ok env CI=1 APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  ranges_match "$app/pyproject.toml" '"packaging>=(2[4-9]|[3-9][0-9])' '"idna<3"' '"attrs>=20"' \
    "\"markdown-it-py\[linkify\]>=([3-9]|[1-9][0-9])[0-9.]*; python_version > '3'\"" '"iniconfig>=([2-9]|[1-9][0-9])'
}

test_rust_newest() {
  say "crates move past their ranges to their newest version, but for one a check holds back"
  local repo app
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/api"
  mkdir -p "$app/src" "$app/kit/src"
  hold_back "$repo" itoa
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
http = "0.2"
http1 = { package = "http", version = "1" }

[target.'cfg(unix)'.dev-dependencies]
fastrand = { workspace = true }
EOF
  printf '[package]\nname = "kit"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nryu = ">=0.2, <1"\n' >"$app/kit/Cargo.toml"
  expect_ok env CI=1 APP_DIR="$app" "$BIN_STUBS/bin/_rust/dependencies"
  ranges_match "$app/Cargo.toml" '^fastrand = "([2-9]|[1-9][0-9])\.' '^itoa = "0\.4"' '^cfg-if = "[1-9]' \
    'package = "base64", version = "(0\.(1[4-9]|[2-9][0-9])|[1-9])' 'path = "kit", version = "0\.1\.0"' '^memchr = "2"' '^ppv-lite86 = "0"' \
    '^http = "0\.2"' 'package = "http", version = "1"'
  ranges_match "$app/kit/Cargo.toml" '^ryu = "[1-9]'
}

test_gem_newest() {
  say "gems move past their ranges to their newest version, but for one a check holds back"
  local repo app stubs="$WORK/gem-newest-stubs" bundler
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/shop"
  bundler="$(command -v bundle)"
  mkdir -p "$app" "$stubs"
  hold_back "$repo" rake
  printf '%s\n' '#!/usr/bin/env bash' "[ \"\$1\" = exec ] || exec \"$bundler\" \"\$@\"" >"$stubs/bundle"
  chmod +x "$stubs/bundle"
  cat >"$app/Gemfile" <<'EOF'
# frozen_string_literal: true

source 'https://rubygems.org'

gem 'base64', require: false
gem 'mustermann', '~> 1.0'
gem 'rack', '2.2.0'
gem 'rake', '12.3.3'
gem 'tilt', '>= 1.0'
gem "thor", ">= 1.0", "< 1.2", require: false
gem 'tzinfo', '~> 2.0'
gem 'csv', '~> 3.0' if ENV['SHOP_REPORTS']
EOF
  expect_ok env BUNDLE_PATH="$WORK/gems" PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rails/dependencies"
  ranges_match "$app/Gemfile" "^gem 'base64', require: false" "^gem 'mustermann', '~> ([2-9]|[1-9][0-9])\." \
    "^gem 'rack', '~> ([3-9]|[1-9][0-9])\." "^gem 'rake', '12\.3\.3'" "^gem 'tilt', '>= 1\.0'" \
    '^gem "thor", "~> [0-9.]+", require: false' "^gem 'tzinfo', '~> " \
    "^gem 'csv', '~> 3\.0' if"
  ranges_match "$app/Gemfile.lock" '^    rake \(12\.3\.3\)'
}

test_swift_newest() {
  say "Swift packages move past their ranges to their newest version, or stay as they were when that fails"
  local repo app name
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/phone"
  mkdir -p "$app/Sources/App"
  for name in Exact Major Held Same; do
    swift_dependency "$WORK/newest-$name"
    git -C "$WORK/newest-$name" tag 1.2.0
    [ "$name" = Same ] || git -C "$WORK/newest-$name" tag 2.0.0
  done
  hold_back "$repo" newest-held
  printf 'public let one = 1\n' >"$app/Sources/App/App.swift"
  cat >"$app/Package.swift" <<EOF
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "App",
  dependencies: [
    .package(url: "file://$WORK/newest-Exact", exact: "1.0.0"),
    .package(url: "file://$WORK/newest-Major", from: "1.0.0"),
    .package(url: "file://$WORK/newest-Held", "1.0.0"..<"1.1.0"),
    .package(url: "file://$WORK/newest-Same", from: "1.0.0"),
  ],
  targets: [.target(name: "App")]
)
EOF
  cp "$app/Package.swift" "$WORK/newest-package"
  expect_fail in_newest "$app" newest range_edits Package.resolved Package.swift false
  grep -q "the newest versions do not install together (above), so Package.swift is as it was" "${LAST_LOG}" ||
    die "a failed move of Swift packages did not say so"
  cmp -s "$app/Package.swift" "$WORK/newest-package" || die "a failed move to the newest versions changed Package.swift"
  expect_ok env APP_DIR="$app" "$BIN_STUBS/bin/_ios/dependencies"
  ranges_match "$app/Package.swift" 'newest-Exact", from: "2\.0\.0"' 'newest-Major", from: "2\.0\.0"' \
    'newest-Held", "1\.0\.0"\.\.<"1\.1\.0"' 'newest-Same", from: "1\.0\.0"'
}

test_held_packages() {
  say "guards fail a package held at one version or under a limit, unless a check says why"
  local repo url='https://example.com/acme'
  forms_repo
  mkdir -p "$repo/web" "$repo/api" "$repo/rs" "$repo/shop" "$repo/phone/App.xcodeproj"
  hold_back "$repo" left-pad
  printf '%s\n' '{' '  "dependencies": { "left-pad": "1.0.0", "ms": "^2.0.0", "vite": "latest", "react": "19.0.0" },' \
    '  "devDependencies": { "eslint": ">=9 <10", "semver": "~7.0.0" },' '  "overrides": { "glob": "13.0.0", "tar": { "ms": "2.0.0" } }' '}' \
    >"$repo/web/package.json"
  mkdir -p "$repo/web/kit" "$repo/web/ui"
  printf '{ "name": "@web/ui", "version": "1.0.0" }\n' >"$repo/web/ui/package.json"
  printf '{ "name": "@web/kit", "dependencies": { "@web/ui": "1.0.0" } }\n' >"$repo/web/kit/package.json"
  printf '%s\n' '[project]' 'name = "api"' 'dependencies = ["idna==3.0", "attrs>=20", "rich~=14.0"]' >"$repo/api/pyproject.toml"
  printf '%s\n' '[dependencies]' 'itoa = "=1.0.0"' 'memchr = "2"' >"$repo/rs/Cargo.toml"
  printf '%s\n' "gem 'rake', '13.0.0'" "gem 'rails', '~> 8.0.1'" "gem 'puma', '>= 5.0'" >"$repo/shop/Gemfile"
  printf '%s\n' ".package(url: \"$url/exact.git\", exact: \"1.0.0\")," ".package(url: \"$url/major\", from: \"1.0.0\")," \
    >"$repo/phone/Package.swift"
  printf '%s\n' "repositoryURL = \"$url/xexact.git\";" 'requirement = { kind = exactVersion; version = 1.0.0; };' \
    "repositoryURL = \"$url/branch\"; requirement = { branch = main; kind = branch; };" \
    "repositoryURL = \"$url/xmajor\"; requirement = { kind = upToNextMajorVersion; minimumVersion = 1.0.0; };" \
    >"$repo/phone/App.xcodeproj/project.pbxproj"
  run_log "$repo/tests/guards"
  assert_eq "$(sed -n 's/^guards: \(.*\): holds \([^ ]*\) .*; say why.*/\1 \2/p' "${LAST_LOG}" | sort | paste -sd , -)" \
    "api/pyproject.toml idna,phone/App.xcodeproj/project.pbxproj xexact,phone/Package.swift exact,rs/Cargo.toml itoa,shop/Gemfile rake,web/package.json eslint,web/package.json glob,web/package.json react" \
    "the packages held back with no check"
}
