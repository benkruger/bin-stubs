#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"

test_shell_scripts() {
  say "a shell app's scripts are its .sh and .bash files and its bash or sh shebang files"
  local repo got
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/lib"
  printf 'echo a\n' >"$repo/a.sh"
  printf 'echo b\n' >"$repo/lib/b.bash"
  printf '%s\n' '#!/usr/bin/env bash' 'echo c' >"$repo/c"
  printf '%s\n' '#!/bin/sh' 'echo d' >"$repo/d"
  printf '%s\n' '#!/usr/bin/env python3' 'print(1)' >"$repo/e"
  got="$(cd "$repo" && printf '%s\n' a.sh lib/b.bash c d e |
    bash -c '. "$1"; shell_scripts' _ "$BIN_STUBS/bin/_shell/lib/scripts.sh")"
  assert_eq "$(printf '%s\n' "$got" | tr '\n' ' ')" "a.sh lib/b.bash c d " "the shell scripts of an app"
}

run_tests test_shell_scripts
