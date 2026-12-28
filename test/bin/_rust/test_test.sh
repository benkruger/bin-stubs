#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases rust test_plants

test_rust_llvm() {
  mac_only test_rust_llvm || return 0
  say "Rust's bin/test uses the installed llvm-cov when there is no rustup"
  local app="$WORK/llvm-app" stubs="$WORK/llvm-tools"
  mkdir -p "$app"
  saying "$stubs/cargo" "echo \"with \$LLVM_COV and \$LLVM_PROFDATA\""
  saying "$stubs/llvm-cov" 'exit 0'
  saying "$stubs/llvm-profdata" 'exit 0'
  ln -s "$(command -v bash)" "$stubs/bash"
  run_log env -u LLVM_COV PATH="$stubs:/usr/bin:/bin" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_rust/test" -p core
  grep -qxF "with $stubs/llvm-cov and $stubs/llvm-profdata" "${LAST_LOG}" || die "Rust's bin/test did not find llvm-cov: $(cat "${LAST_LOG}")"
}

test_rust_offline_test() { rust_offline test; }

language_sections rust testbar test_plants
run_tests test_rust_offline_test test_rust_llvm
