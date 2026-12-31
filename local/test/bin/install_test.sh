#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_install() {
  say "install puts every command and what it needs in ~/.local, and says when that is not on your PATH"
  local home="$WORK/home" name
  mkdir -p "$home/.local/bin"
  : >"$home/.local/bin/own"
  expect_ok env HOME="$home" "$LOCAL/bin/install"
  for name in "$LOCAL"/commands/*; do
    [ -x "$home/.local/bin/${name##*/}" ] || die "install left out ${name##*/}"
    grep -qw -- "${name##*/}" "$LAST_LOG" || die "install did not name ${name##*/}"
  done
  diff -r "$LOCAL/lib" "$home/.local/lib" >&2 || die "install left out a part the commands share"
  [ -e "$home/.local/bin/own" ] || die "install deleted a command it did not put there"
  grep -q "is not on your PATH" "$LAST_LOG" || die "install did not say its folder is not on the PATH"
  expect_ok env HOME="$home" PATH="$home/.local/bin:$PATH" "$LOCAL/bin/install"
  ! grep -q "is not on your PATH" "$LAST_LOG" || die "install said its folder is not on the PATH when it is"
}

run_tests test_install
