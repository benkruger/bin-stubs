#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate

ranges_of() {
  jq -r '[.dependencies, .devDependencies] | map(objects | to_entries[])[] | "\(.key) \(.value)"' "$1" | paste -sd , -
}

newest_npm() { HELD=left-pad helper_probe "$app" typescript/bin/lib/npm.sh npm_newest "$@"; }

test_npm_newest() {
  say "npm packages move past their ranges to their newest version, but for one a check holds back"
  local repo app before after
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/web"
  mkdir "$app"
  jq -n '{name: "web", dependencies: {isarray: "~2.0.0", "left-pad": "1.0.0", ms: "1.0.0", nanoid: "^3.0.0"}}' >"$app/package.json"
  before="$(cat "$app/package.json")"
  expect_fail newest_npm bash -c 'touch package-lock.json; exit 1'
  grep -q "the newest versions do not install together (above), so package.json is as it was" "${LAST_LOG}" ||
    die "a failed move to the newest versions did not say so"
  assert_eq "$(cat "$app/package.json")" "$before" "package.json after the newest versions did not install"
  [ ! -e "$app/package-lock.json" ] || die "a failed move to the newest versions left a lockfile behind"
  expect_ok newest_npm npm update
  after="$(ranges_of "$app/package.json")"
  [[ "$after" =~ ^isarray\ ~2\.0\.0,left-pad\ 1\.0\.0,ms\ \^[2-9][0-9.]*,nanoid\ \^([0-9]+)\.[0-9.]+$ ]] ||
    die "npm packages did not move to their newest version: $after"
  [ "${BASH_REMATCH[1]}" -gt 3 ] || die "nanoid stayed on its old major version: $after"
  (cd "$app" && npm pkg set "dependencies.nanoid=^3.0.0")
  cp "$app/package-lock.json" "$WORK/lock.keep"
  expect_fail newest_npm bash -c 'echo broken >package-lock.json; exit 1'
  cmp -s "$app/package-lock.json" "$WORK/lock.keep" || die "a failed move to the newest versions changed the lockfile"
  npm_config_registry=http://127.0.0.1:1 npm_config_fetch_retries=0 expect_fail newest_npm true
  grep -q "ECONNREFUSED" "${LAST_LOG}" || die "a registry that does not answer was not named"
}

run_tests test_npm_newest
