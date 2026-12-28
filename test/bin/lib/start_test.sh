#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load gate

test_start() {
  say "a language's script starts in the app it is given and stops on another toolchain, but not in CI"
  local repo app
  repo="$(gate_repo)"
  keep "$repo"
  app="$(cd "$repo/app" && pwd)"
  gate_script "$repo/bin/_x/show" <<'EOF'
printf "%s\n" "$PWD" "$root" "${here##*/}"
EOF
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/show"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' "$app" "$app" _x)" "where a script given an app starts"
  expect_ok "$repo/bin/_x/show"
  assert_eq "$(sed -n 2p "${LAST_LOG}")" "$(cd "$repo" && pwd)" "where a script given no app starts"
  printf '%s\n' '#!/usr/bin/env bash' 'toolchain_check() {' "  echo \"checked \${1##*/}\"" '  return 1' '}' \
    >"$repo/bin/_x/lib/toolchain.sh"
  gate_script "$repo/bin/_x/step" <<<$'toolchain_ready\necho ran'
  run_log env -u CI APP_DIR="$repo/app" "$repo/bin/_x/step"
  assert_rc 1 "a script on another toolchain"
  assert_eq "$(cat "${LAST_LOG}")" "checked app" "what a script on another toolchain did"
  expect_ok env CI=1 APP_DIR="$repo/app" "$repo/bin/_x/step"
  assert_eq "$(cat "${LAST_LOG}")" "ran" "what a script in CI did"
}

run_tests test_start
