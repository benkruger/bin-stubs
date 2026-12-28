#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load twins

test_rust_dependencies() { lang_dependencies rust; }

test_rust_dependencies_no_install() {
  say "Rust's bin/dependencies never lets rustup install a toolchain"
  local stubs="$WORK/no-install" app="$WORK/no-install-app"
  mkdir -p "$stubs" "$app"
  cat >"$stubs/cargo" <<'EOF'
#!/usr/bin/env bash
[ "$1" != metadata ] || exec echo '{"packages":[]}'
printf 'RUSTUP_AUTO_INSTALL=%s\n' "${RUSTUP_AUTO_INSTALL:-}"
EOF
  chmod +x "$stubs/cargo"
  run_log env -u RUSTUP_AUTO_INSTALL PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rust/dependencies"
  assert_rc 0 "Rust dependencies with a stand-in cargo"
  grep -qx "RUSTUP_AUTO_INSTALL=0" "${LAST_LOG}" || die "Rust bin/dependencies let rustup install a toolchain"
}

run_tests test_rust_dependencies test_rust_dependencies_no_install
