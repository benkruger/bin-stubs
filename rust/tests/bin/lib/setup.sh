#!/usr/bin/env bash

export REPO_IGNORE=target/
export SOURCE=src/lib.rs
export LINT=tests/needless.rs LINT_FIND=needless_return
export LINT_BODY=$'fn needless() -> i32 {\n    return 1;\n}\n\n#[test]\nfn needless_is_one() {\n    assert_eq!(needless(), 1);\n}'

offline() {
  local script="$1" stubs="$WORK/offline-cargo" app="$WORK/offline-app"
  say "Rust's bin/$script never reaches the network"
  mkdir -p "$app"
  git init -q "$app"
  give_bin rust "$app"
  saying "$stubs/cargo" "printf 'CARGO_NET_OFFLINE=%s\\n' \"\${CARGO_NET_OFFLINE:-}\""
  run_log env -u CARGO_NET_OFFLINE CI=1 PATH="$stubs:$PATH" "$app/bin/$script"
  grep -qx "CARGO_NET_OFFLINE=true" "${LAST_LOG}" || die "Rust bin/$script let cargo reach the network"
  ! grep -qx "CARGO_NET_OFFLINE=" "${LAST_LOG}" || die "Rust bin/$script ran cargo online"
}

add_member() {
  printf '\n[workspace]\nmembers = ["extra"]\n' >>"$app/Cargo.toml"
  mkdir -p "$app/extra/src"
  printf '[package]\nname = "extra"\nversion = "0.1.0"\nedition = "2021"\n' >"$app/extra/Cargo.toml"
  printf '%s\n' "$@" >"$app/extra/src/lib.rs"
  expect_ok leaf dependencies
}

clean_audit cargo audit
