#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases node_sources seeds test_plants

root_sources() {
  local app="$1" lang="$2" ext=js dir
  [ "$lang" != typescript ] || ext=ts
  doubling "$app/server.$ext"
  no_twin_for "$app" "$lang" "server.$ext" "tests/server.test.$ext" --all
  no_twin_for "$app" "$lang" "server.$ext" "tests/server.test.$ext" "server.$ext"
  doubling_twin "$app/tests/server.test.$ext" "../server.$ext" "$lang"
  holds_sources "$app" "$lang" 2 --all
  holds_sources "$app" "$lang" 1 "server.$ext"
  holds_sources "$app" "$lang" 1 "tests/server.test.$ext"
  grep -v -- "-1" "$app/tests/server.test.$ext" >"$WORK/half"
  cat "$WORK/half" >"$app/tests/server.test.$ext"
  expect_fail leaf "$app" "$lang" test --all
  grep -q "^bin/test: server.$ext at .* (need 100% each)" "${LAST_LOG}" || die "$lang test passed a root source below the bar"
  rm "$app/tests/server.test.$ext"
  if [ "$lang" != typescript ]; then
    doubling_twin "$app/server.test.$ext" "./server.$ext" "$lang"
    holds_sources "$app" "$lang" 2 --all
    holds_sources "$app" "$lang" 1 "server.test.$ext"
    rm "$app/server.test.$ext"
  fi
  doubling_twin "$app/tests/server.test.$ext" "../server.$ext" "$lang"
  mkdir "$WORK/root-only"
  mv "$app/src" "$WORK/root-only/src"
  mkdir "$WORK/root-only/tests"
  for dir in "$app"/tests/*; do
    [ "${dir##*/}" = "server.test.$ext" ] || mv "$dir" "$WORK/root-only/tests/"
  done
  holds_sources "$app" "$lang" 1 --all
  mv "$WORK/root-only/src" "$app/src"
  mv "$WORK/root-only/tests"/* "$app/tests/"
  rm -r "$WORK/root-only"
  rm "$app/server.$ext" "$app/tests/server.test.$ext"
}

section_root_sources() {
  local lang="$1" app
  committed_app
  root_sources "$app" "$lang"
}

language_sections typescript testbar test_plants root_sources strays
