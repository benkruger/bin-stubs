#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
# shellcheck source=../../../bin/lib/script-words.sh
. "$BIN_STUBS/bin/lib/script-words.sh"

words_of() {
  node -e "$SCRIPT_WORDS"'console.log(JSON.stringify(commands(process.argv[1])));' "$1"
}

test_script_words() {
  say "a package script is read the way a shell splits it"
  assert_eq "$(words_of 'next dev')" '[["next","dev"]]' "a plain command"
  assert_eq "$(words_of "NODE_OPTIONS='--import ./a.js' node")" '[["NODE_OPTIONS=--import ./a.js","node"]]' "a word quoted in part"
  assert_eq "$(words_of "PORT=\${PORT:-3111} next")" "[[\"PORT=\${PORT:-3111}\",\"next\"]]" "a word with a default"
  assert_eq "$(words_of 'a "b; c \" d" "" e\ f')" '[["a","b; c \" d","","e f"]]' "quotes, an empty word and an escaped space"
  assert_eq "$(words_of 'a; b & c')" '[["a"],["b"],["c"]]' "three commands"
  assert_eq "$(words_of 'a || b')" '[["a"],[],["b"]]' "a command after another"
  assert_eq "$(words_of 'a &')" '[["a"],[]]' "a command left running"
  assert_eq "$(words_of 'a 2>&1 &>log')" '[["a","2>&1","&>log"]]' "a redirect"
  assert_eq "$(words_of "a -p \$(b (c) | d) e; f")" "[[\"a\",\"-p\",\"\$(b (c) | d)\",\"e\"],[\"f\"]]" "a word another command prints"
  assert_eq "$(words_of '(a; b)')" '[[],["a"],["b"],[]]' "a group"
}

run_tests test_script_words
