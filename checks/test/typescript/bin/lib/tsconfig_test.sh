#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate

tsconfig_probe() { helper_probe "$PWD" typescript/bin/lib/tsconfig.sh "$@" 2>&1; }

looks_up() { [ -d "$(type_lookup_dir)/node_modules/@types/plant" ]; }

test_tsconfig() {
  say "the shared tsconfig checks name what loosens the types and where types are looked up"
  local config="$WORK/shown.json"
  printf '{ "compilerOptions": { "strict": true, "skipLibCheck": true } }\n' >"$config"
  assert_eq "$(tsconfig_probe tsconfig_loose "$config")" "" "a strict tsconfig"
  run_log tsconfig_probe skipped_declarations "$config" src/a.ts src/b.d.ts
  assert_rc 1 "an app's own declarations under skipLibCheck"
  assert_eq "$(cat "${LAST_LOG}")" "bin/build: skipLibCheck skips the app's own src/b.d.ts" "what it printed"
  run_log tsconfig_probe skipped_declarations "$config" src/a.ts
  assert_rc 0 "an app with no declarations of its own"
  printf '{ "compilerOptions": {} }\n' >"$config"
  mkdir -p "$WORK/tsc"
  saying "$WORK/tsc/5" 'echo "Version 5.9.3"'
  saying "$WORK/tsc/6" 'echo "Version 6.0.3"'
  run_log tsconfig_probe tsconfig_loose "$config" "$WORK/tsc/5"
  assert_eq "$(cat "${LAST_LOG}")" "bin/build: tsconfig turns type checking down: strict is not true" \
    "a tsconfig that leaves strict out under TypeScript 5"
  assert_eq "$(tsconfig_probe tsconfig_loose "$config" "$WORK/tsc/6")" "" "the same tsconfig under TypeScript 6, where strict is on when left out"
  run_log tsconfig_probe skipped_declarations "$config" src/b.d.ts
  assert_rc 0 "an app's own declarations tsc checks"
  mkdir -p "$WORK/typed/node_modules/@types/plant"
  export -f looks_up
  cd "$WORK/typed" || return
  tsconfig_probe looks_up || die "the type lookup folder does not reach the app's node_modules"
}

run_tests test_tsconfig
