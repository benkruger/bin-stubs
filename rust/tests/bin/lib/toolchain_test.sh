#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_rust_channel() {
  say "Rust's toolchain check keeps the version a named channel stands for"
  local stubs="$WORK/rustc-stub" app="$WORK/rs"
  mkdir -p "$app"
  printf '[toolchain]\nchannel = "stable"\n' >"$app/rust-toolchain.toml"
  saying "$stubs/rustc" 'echo "rustc 1.99.0 (abc 2099-01-01)"'
  assert_eq "$(PATH="$stubs:$PATH" bash -c '. "$1" && toolchain_check "$2" && printf "%s\n" "${TOOLCHAIN_VERSION:-}"' _ \
    "$BIN_STUBS/rust/bin/lib/toolchain.sh" "$app")" "rustc 1.99.0 (abc 2099-01-01)" "the version a named channel stands for"
}

test_rust_toolchain_missing() {
  say "the Rust toolchain check names a pin with no channel and a missing rustc"
  local app="$WORK/rust-app" stubs="$WORK/rust-tools"
  mkdir -p "$app"
  printf '[toolchain]\n' >"$app/rust-toolchain.toml"
  says "toolchain: rust-toolchain.toml has no channel" "a pin with no channel" toolchain_probe toolchain_check "$app"
  printf "[toolchain]\nchannel = '1.90'\n" >"$app/rust-toolchain.toml"
  saying "$stubs/rustc" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: rustc is not installed; rust-toolchain.toml pins 1.90" "a computer with no rustc" \
    toolchain_probe toolchain_check "$app"
}

section_toolchain() {
  committed_app
  wrong_pin rust-toolchain.toml $'[toolchain]\nchannel = "1.0.0"'
}

run_sections toolchain
run_tests test_rust_channel test_rust_toolchain_missing
