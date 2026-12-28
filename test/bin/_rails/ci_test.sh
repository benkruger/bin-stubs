#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load changed_plants ci_plants newest same_checks smoke unsafe

section_advisories() {
  local repo app
  committed_app
  hold_back "$repo" rake
  perl -pi -e "print \"gem 'rake', '12.3.2'\\n\" if /^gem 'rubocop'/" "$app/Gemfile"
  expect_ok leaf "$app" "$lang" dependencies
  : >"$WORK/advisory-db.marker"
  REAL_AUDIT=1 expect_fail leaf_only lint "$app" "$lang" ci
  grep -q "Name: rake" "${LAST_LOG}" || die "rails bin/ci let a gem with an advisory through"
  [ "$BUNDLER_AUDIT_DB/.git/FETCH_HEAD" -nt "$WORK/advisory-db.marker" ] ||
    die "rails bin/ci updated an advisory database other sections share"
  mkdir -p "$app/config"
  printf '%s\n' '---' 'ignore:' '  - CVE-2020-8130' >"$app/config/bundler-audit.yml"
  REAL_AUDIT=1 expect_ok leaf_only lint "$app" "$lang" ci
}

language_sections rails smoke same_checks ci_plants changed_plants unsafe advisories
