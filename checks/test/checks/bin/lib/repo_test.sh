#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../harness/suite.sh"

test_repo() {
  say "the checks scripts start at the repo's top, read every app's files and name a missing tool"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/checks/bin/lib" "$repo/web"
  cp "$BIN_STUBS"/checks/bin/lib/{app,repo}.sh "$repo/checks/bin/lib/"
  printf 'web\nchecks\n' >"$repo/.apps"
  printf '# Notes\n' >"$repo/web/notes.md"
  saying "$repo/checks/bin/show" ". \"\$(dirname \"\${BASH_SOURCE[0]}\")/lib/repo.sh\"" 'read_paths' 'pick_files is_markdown' \
    "printf '%s\n' \"\$root\" \"\$PWD\" \"\${FILES[@]}\"" 'needs_tool bash' 'needs_tool no-such-tool'
  run_log "$repo/checks/bin/show"
  assert_rc 1 "a script whose tool is missing"
  repo="$(cd "$repo" && pwd)"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' "$repo" "$repo" web/notes.md \
    "bin/show: no-such-tool is not installed (brew install no-such-tool)")" "what the script said"
}

run_tests test_repo
