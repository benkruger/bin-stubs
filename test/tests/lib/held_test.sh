#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load guards newest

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

run_tests test_held_packages
