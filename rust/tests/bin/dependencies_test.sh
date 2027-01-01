#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

test_rust_dependencies_no_install() {
  say "Rust's bin/dependencies never lets rustup install a toolchain"
  local stubs="$WORK/no-install" app="$WORK/no-install-app"
  mkdir -p "$stubs"
  give_bin rust "$app"
  : >"$app/Cargo.toml"
  cat >"$stubs/cargo" <<'EOF'
#!/usr/bin/env bash
[ "$1" != metadata ] || exec echo '{"packages":[]}'
printf 'RUSTUP_AUTO_INSTALL=%s\n' "${RUSTUP_AUTO_INSTALL:-}"
EOF
  chmod +x "$stubs/cargo"
  run_log env -u RUSTUP_AUTO_INSTALL CI=1 PATH="$stubs:$PATH" "$app/bin/dependencies"
  assert_rc 0 "Rust dependencies with a stand-in cargo"
  grep -qx "RUSTUP_AUTO_INSTALL=0" "${LAST_LOG}" || die "Rust bin/dependencies let rustup install a toolchain"
}

test_rust_newest() {
  say "crates move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/api"
  git init -q "$app"
  mkdir -p "$app/src" "$app/kit/src"
  : >"$app/src/lib.rs"
  : >"$app/kit/src/lib.rs"
  cat >"$app/Cargo.toml" <<'EOF'
[package]
name = "api"
version = "0.1.0"
edition = "2021"

[workspace]
members = ["kit"]

[workspace.dependencies]
fastrand = "1.9"

[dependencies]
itoa = "0.4"
cfg-if = "=1.0.0"
base = { package = "base64", version = "0.13", default-features = false }
kit = { path = "kit", version = "0.1.0" }
memchr = "2"
ppv-lite86 = "0"
fastrand = { workspace = true }

[target.'cfg(unix)'.dependencies]
http = "0.2"
EOF
  printf '[package]\nname = "kit"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nryu = ">=0.2, <1"\n' >"$app/kit/Cargo.toml"
  give_bin rust "$app"
  expect_ok env CI=1 HELD=itoa "$app/bin/dependencies"
  ranges_match "$app/Cargo.toml" '^fastrand = "([2-9]|[1-9][0-9])\.' '^itoa = "0\.4"' '^cfg-if = "[1-9]' \
    'package = "base64", version = "(0\.(1[4-9]|[2-9][0-9])|[1-9])' 'path = "kit", version = "0\.1\.0"' '^memchr = "2"' '^ppv-lite86 = "0"' \
    '^http = "[1-9]'
  ranges_match "$app/kit/Cargo.toml" '^ryu = "[1-9]'
  cp "$app/Cargo.lock" "$WORK/lock.keep"
  export CI=1 CARGO_HOME="$WORK/cargo-again"
  expect_ok "$app/bin/dependencies" --locked
  expect_ok "$app/bin/dependencies" --check
  perl -pi -e 's/^itoa = .*/itoa = "1"/' "$app/Cargo.toml"
  expect_fail "$app/bin/dependencies" --locked
  cmp -s "$app/Cargo.lock" "$WORK/lock.keep" || die "bin/dependencies --locked changed the lockfile"
}

test_rust_put_back() {
  say "Rust's bin/dependencies puts back Cargo.toml and Cargo.lock when the newest versions do not install"
  local app="$WORK/api" stubs="$WORK/stubs" had
  git init -q "$app"
  give_bin rust "$app"
  saying "$stubs/cargo" "[ \"\$1\" != metadata ] || exec echo '{\"packages\":[]}'" 'cat Cargo.toml' 'echo new >Cargo.lock' 'exit 1'
  for had in "" old; do
    printf '%s\n' '[dependencies]' 'itoa = "=0.4.0"' >"$app/Cargo.toml"
    [ -z "$had" ] || printf 'old\n' >"$app/Cargo.lock"
    expect_fail env CI=1 PATH="$stubs:$PATH" "$app/bin/dependencies"
    ! grep -q '"=0\.4\.0"' "${LAST_LOG}" || die "the install did not see the newest ranges"
    grep -q "the newest versions do not install together (above), so Cargo.toml is as it was" "${LAST_LOG}" ||
      die "a failed move to the newest versions did not say so"
    ranges_match "$app/Cargo.toml" '^itoa = "=0\.4\.0"'
    assert_eq "$(cat "$app/Cargo.lock" 2>/dev/null)" "$had" "Cargo.lock after a failed move"
  done
}

test_rust_audit() {
  say "cargo audit passes a safe lockfile, names an unsafe crate, and says when it got no answer or could not run"
  local app="$WORK/api" stubs="$WORK/stubs"
  export REAL_AUDIT=1
  git init -q "$app"
  give_bin rust "$app"
  printf '%s\n' '[package]' 'name = "app"' 'version = "0.1.0"' >"$app/Cargo.toml"
  printf '%s\n' 'version = 4' '' '[[package]]' 'name = "app"' 'version = "0.1.0"' >"$app/Cargo.lock"
  expect_ok "$app/bin/dependencies" --audit
  printf '%s\n' 'dependencies = ["time"]' '' '[[package]]' 'name = "time"' 'version = "0.1.43"' \
    'source = "registry+https://github.com/rust-lang/crates.io-index"' >>"$app/Cargo.lock"
  says "bin/dependencies: cargo audit found an unsafe package (above)" "an unsafe crate" "$app/bin/dependencies" --audit
  HTTPS_PROXY=http://127.0.0.1:9 says "bin/dependencies: the network did not answer cargo audit (above)" "an audit with no network" \
    "$app/bin/dependencies" --audit
  saying "$stubs/cargo" 'exit 1'
  PATH="$stubs:$PATH" says "bin/dependencies: cargo audit could not run (above)" "an audit that breaks" "$app/bin/dependencies" --audit
}

toml_kinds() {
  perl -e 'require shift; print join(" ", map { "$_->{path}[0]=$_->{type}" } toml_file(shift)), "\n"' \
    "$BIN_STUBS/rust/bin/lib/toml.pl" "$1"
}

test_toml_forms() {
  say "the TOML reader reads every kind of key and value, and refuses a line with no key or a version with no quotes"
  local file="$WORK/a.toml"
  printf '%s\n' "'a' = '''x'''" '"b" = 1.5' 'c = true' 'd = """' 'x' '"""' "e = 'y'" >"$file"
  assert_eq "$(toml_kinds "$file")" "a=string b=float c=bool d=string e=string" "the kinds in a TOML file"
  printf '= 1\n' >"$file"
  says "line 1: no key" "a line with no key" toml_kinds "$file"
  printf 'version = 1.0.0\n' >"$file"
  says "line 1: no value" "an unquoted version" toml_kinds "$file"
}

run_sections installs
run_tests test_rust_dependencies_no_install test_rust_newest test_rust_put_back test_rust_audit test_toml_forms
