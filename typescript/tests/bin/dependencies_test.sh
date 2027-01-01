#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

never_installed() { rm -rf "$app/node_modules"; }

section_audit() {
  local app
  committed_app
  export REAL_AUDIT=1
  npm_set dependencies.lodash=4.17.20
  rm "$app/package-lock.json"
  expect_fail leaf ci --force
  said "run bin/dependencies" "ci ran with a package missing"
  HELD=$HELD$'\nlodash' expect_ok leaf dependencies
  expect_fail leaf ci --force
  said "npm audit found a moderate or worse advisory" "ci let a package with an advisory through"
  grep -qE "^lodash +" "${LAST_LOG}" || die "$lang audit failed without naming lodash's advisory"
}

npm_app() {
  app="$WORK/web"
  git init -q "$app"
  give_bin "$lang" "$app"
}

test_check() {
  say "$lang bin/dependencies --check names what is missing or does not match, and passes packages that match"
  local app stubs="$WORK/npm-ls"
  npm_app
  saying "$stubs/npm" "[ ! -f \"$WORK/unmatched\" ]"
  export PATH="$stubs:$PATH"
  says "packages: node_modules is missing; run bin/dependencies" "an app with no node_modules" "$app/bin/dependencies" --check
  mkdir "$app/node_modules"
  : >"$WORK/unmatched"
  says "packages: node_modules does not match package.json; run bin/dependencies" "an app whose packages do not match" \
    "$app/bin/dependencies" --check
  rm "$WORK/unmatched"
  says "packages: package-lock.json is missing; run bin/dependencies" "an app with no lockfile" "$app/bin/dependencies" --check
  printf '{ "packages": { "node_modules/ms": { "version": "2.0.0" } } }\n' >"$app/package-lock.json"
  printf '{ "packages": { "node_modules/ms": { "version": "1.0.0" } } }\n' >"$app/node_modules/.package-lock.json"
  says "packages: node_modules does not match package-lock.json; run bin/dependencies" "an app on another version" \
    "$app/bin/dependencies" --check
  cp "$app/package-lock.json" "$app/node_modules/.package-lock.json"
  expect_ok "$app/bin/dependencies" --check
}

test_audit() {
  say "$lang bin/dependencies --audit passes safe packages, and says whether it found an advisory, got no answer or could not run"
  local app stubs="$WORK/npm-audit" said want
  npm_app
  saying "$stubs/npm" 'echo "found 0 vulnerabilities"'
  PATH="$stubs:$PATH" expect_ok "$app/bin/dependencies" --audit
  while IFS='|' read -r said want; do
    saying "$stubs/npm" "echo '$said'" 'exit 1'
    PATH="$stubs:$PATH" expect_fail "$app/bin/dependencies" --audit
    assert_eq "$(cat "${LAST_LOG}")" "$said"$'\n'"bin/dependencies: $want (above)" "what an audit that says $said says"
  done <<'EOF'
1 moderate severity vulnerability|npm audit found a moderate or worse advisory
npm error network timeout at: https://example.com|the network did not answer npm audit
npm error audit endpoint returned an error|npm audit could not run
EOF
}

ranges_of() {
  jq -r '[.dependencies, .devDependencies] | map(objects | to_entries[])[] | "\(.key) \(.value)"' "$1" | paste -sd , -
}

test_newest() {
  say "$lang packages move past their ranges to their newest version, but for one a check holds back"
  local app stubs="$WORK/npm-update" before after
  npm_app
  export CI=1 HELD=left-pad
  jq -n '{name: "web", dependencies: {isarray: "~2.0.0", "left-pad": "1.0.0", ms: "1.0.0", nanoid: "^3.0.0"}}' >"$app/package.json"
  before="$(cat "$app/package.json")"
  saying "$stubs/npm" "[ \"\$1\" = update ] || exec \"$(command -v npm)\" \"\$@\"" 'echo broken >package-lock.json' 'exit 1'
  PATH="$stubs:$PATH" expect_fail "$app/bin/dependencies"
  said "the newest versions do not install together (above), so package.json is as it was"
  assert_eq "$(cat "$app/package.json")" "$before" "package.json after the newest versions did not install"
  [ ! -e "$app/package-lock.json" ] || die "a failed move to the newest versions left a lockfile behind"
  expect_ok "$app/bin/dependencies"
  after="$(ranges_of "$app/package.json")"
  [[ "$after" =~ ^isarray\ ~2\.0\.0,left-pad\ 1\.0\.0,ms\ \^[2-9][0-9.]*,nanoid\ \^([0-9]+)\.[0-9.]+$ ]] ||
    die "npm packages did not move to their newest version: $after"
  [ "${BASH_REMATCH[1]}" -gt 3 ] || die "nanoid stayed on its old major version: $after"
  cp "$app/package-lock.json" "$WORK/lock.keep"
  rm -rf "$app/node_modules"
  expect_ok "$app/bin/dependencies" --locked
  expect_ok "$app/bin/dependencies" --check
  npm_set "dependencies.nanoid=^3.0.0"
  expect_fail "$app/bin/dependencies" --locked
  cmp -s "$app/package-lock.json" "$WORK/lock.keep" || die "bin/dependencies --locked changed the lockfile"
  PATH="$stubs:$PATH" expect_fail "$app/bin/dependencies"
  cmp -s "$app/package-lock.json" "$WORK/lock.keep" || die "a failed move to the newest versions changed the lockfile"
  npm_config_registry=http://127.0.0.1:1 npm_config_fetch_retries=0 expect_fail "$app/bin/dependencies"
  said "ECONNREFUSED" "a registry that does not answer was not named"
}

run_sections installs audit
run_tests test_check test_audit test_newest
