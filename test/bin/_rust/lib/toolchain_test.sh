#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load language language_cases toolchain

test_rust_channel() {
  say "Rust's toolchain check keeps the version a named channel stands for"
  local stubs="$WORK/rustc-stub" app="$WORK/rs"
  mkdir -p "$app"
  printf '[toolchain]\nchannel = "stable"\n' >"$app/rust-toolchain.toml"
  saying "$stubs/rustc" 'echo "rustc 1.99.0 (abc 2099-01-01)"'
  assert_eq "$(PATH="$stubs:$PATH" bash -c '. "$1" && toolchain_check "$2" && printf "%s\n" "${TOOLCHAIN_VERSION:-}"' _ \
    "$BIN_STUBS/bin/_rust/lib/toolchain.sh" "$app")" "rustc 1.99.0 (abc 2099-01-01)" "the version a named channel stands for"
}

test_rust_toolchain_missing() {
  say "the Rust toolchain check names a pin with no channel and a missing rustc"
  local app="$WORK/rust-app" stubs="$WORK/rust-tools"
  mkdir -p "$app"
  printf '[toolchain]\n' >"$app/rust-toolchain.toml"
  says "toolchain: rust-toolchain.toml has no channel" "a pin with no channel" toolchain_probe rust toolchain_check "$app"
  printf "[toolchain]\nchannel = '1.90'\n" >"$app/rust-toolchain.toml"
  saying "$stubs/rustc" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: rustc is not installed; rust-toolchain.toml pins 1.90" "a computer with no rustc" \
    toolchain_probe rust toolchain_check "$app"
}

test_rust_checked_once() { checked_once rust; }

language_sections rust toolchain
run_tests test_rust_channel test_rust_checked_once test_rust_toolchain_missing
