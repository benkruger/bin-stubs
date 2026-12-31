#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

test_rust_llvm() {
  mac_only test_rust_llvm || return 0
  say "Rust's bin/test uses the installed llvm-cov when there is no rustup"
  local app="$WORK/llvm-app" stubs="$WORK/llvm-tools"
  give_bin rust "$app"
  saying "$stubs/cargo" "echo \"with \$LLVM_COV and \$LLVM_PROFDATA\""
  saying "$stubs/llvm-cov" 'exit 0'
  saying "$stubs/llvm-profdata" 'exit 0'
  ln -s "$(command -v bash)" "$stubs/bash"
  run_log env -u LLVM_COV PATH="$stubs:/usr/bin:/bin" FLOW_CHECKED_APP="$app" "$app/bin/test"
  grep -qxF "with $stubs/llvm-cov and $stubs/llvm-profdata" "${LAST_LOG}" || die "Rust's bin/test did not find llvm-cov: $(cat "${LAST_LOG}")"
}

test_rust_offline_test() { offline "test"; }

section_testbar() {
  local app body
  committed_app
  body=$'pub fn add(a: i32, b: i32) -> i32 {\n    a + b\n}\n\npub fn untested() -> i32 {\n    1\n}\n\n'
  body+=$'#[cfg(test)]\nmod tests {\n    use super::add;\n\n    #[test]\n    fn adds() {\n'
  body+=$'        assert_eq!(add(1, 2), 3);\n    }\n}'
  coverage_gap "$body" 'src/lib\.rs( +[0-9.%-]+){6} +[0-9]+ +[1-9][0-9]* +[0-9.]+%'
}

section_test_plants() {
  local app
  committed_app
  add_member '#[must_use]' 'pub fn twice(n: i32) -> i32 {' '    return n * 2;' '}'
  expect_fail leaf "test"
  said "extra/src/lib.rs" "coverage skipped a workspace member"
  put_back
  expect_ok leaf "test" src/lib.rs Cargo.toml
  said "coverage bar held" "test took a path it was handed as a test filter"
}

run_sections testbar test_plants
run_tests test_rust_offline_test test_rust_llvm
