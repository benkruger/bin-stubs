#!/usr/bin/env bash

section_features() {
  local lang="$1" app step
  committed_app
  cp "$app/src/lib.rs" "$WORK/lib.keep"
  printf '\n[features]\nextra = []\n' >>"$app/Cargo.toml"
  mkdir "$app/tests"
  printf '%s\n' '#[test]' 'fn adds() {' '    assert_eq!(app::add(1, 2), 3);' '}' >"$app/tests/add.rs"
  printf '%s\n' '#[cfg(feature = "extra")]' '#[must_use]' 'pub fn add(a: i32, b: i32) -> i32 {' '    b + a' '}' '' \
    '#[cfg(not(feature = "extra"))]' '#[must_use]' 'pub fn add(a: i32, b: i32) -> i32 {' '    a + b' '}' >"$app/src/lib.rs"
  for step in lint build test; do
    expect_ok leaf "$app" "$lang" "$step"
  done
  printf '%s\n' '' '#[cfg(feature = "extra")]' '#[must_use]' 'pub fn sub(a: i32, b: i32) -> i32 {' '    return a - b;' '}' >>"$app/src/lib.rs"
  expect_fail leaf "$app" "$lang" lint
  grep -q "needless_return" "${LAST_LOG}" || die "rust lint skipped a feature that is off by default"
  expect_fail leaf "$app" "$lang" test
  grep -q "src/lib\.rs .*66\.67%" "${LAST_LOG}" || die "rust test did not name the untested source: $(cat "${LAST_LOG}")"
  printf '%s\n' '' '#[cfg(feature = "extra")]' '#[must_use]' 'pub fn wrong() -> i32 {' '    "x"' '}' >>"$app/src/lib.rs"
  expect_fail leaf "$app" "$lang" build
  grep -q "mismatched types" "${LAST_LOG}" || die "rust build skipped a feature that is off by default"
  grep -qxF "bin/build: this ran with every feature on; make two that cannot be on together say so with compile_error!" "${LAST_LOG}" ||
    die "rust build did not say which features it had on"
  printf 'other = []\n' >>"$app/Cargo.toml"
  cp "$WORK/lib.keep" "$app/src/lib.rs"
  printf '%s\n' '' '#[cfg(all(feature = "extra", feature = "other"))]' 'compile_error!("pick one");' >>"$app/src/lib.rs"
  for step in lint build test; do
    expect_ok leaf "$app" "$lang" "$step"
    grep -qxF "bin/$step: this app's features cannot all be on at once here, so only the default ones were checked" "${LAST_LOG}" ||
      die "rust $step did not say it left features out"
  done
}
