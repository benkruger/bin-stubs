#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

section_modules() {
  local app crate file
  committed_app
  mkdir -p "$app/src/nest/inline" "$app/src/bin" "$app/tests" "$app/src/sys" "$app/tools"
  printf '%s\n' '' 'mod nest;' '#[path = "far/away.rs"]' 'mod away;' 'mod inner {' '    mod leaf;' '}' \
    'pub const NOTE: &str = "mod fake;";' "pub const QUOTE: char = '\"';" 'pub const URL: &str = "https://example.com";' \
    'mod after;' 'pub const DIR: &str = r"C:\";' 'mod rawafter;' '#[cfg_attr(unix, path = "sys/unix.rs")]' \
    '#[cfg_attr(windows, path = "sys/windows.rs")]' 'mod sys;' 'mod incl;' >>"$app/src/lib.rs"
  printf '%s\n' '' '[[bin]]' '"name" = "quoted"' '"path" = "tools/quoted.rs"' >>"$app/Cargo.toml"
  printf '%s\n' 'mod deep;' 'mod inline {' '    #[path = "x.rs"]' '    mod y;' '}' >"$app/src/nest.rs"
  mkdir -p "$app/src/far" "$app/src/inner"
  for file in src/nest/deep src/nest/inline/x src/far/sib src/inner/leaf src/after src/rawafter src/sys/unix src/sys/windows \
    tests/smoke src/orphan src/fake; do
    : >"$app/$file.rs"
  done
  printf 'mod sib;\n' >"$app/src/far/away.rs"
  printf '%s\n' 'pub const INC: &str = include!("inc.rs");' >"$app/src/incl.rs"
  printf '"inc"\n' >"$app/src/inc.rs"
  printf 'fn main() {}\n' | tee "$app/src/bin/tool.rs" >"$app/tools/quoted.rs"
  mkdir -p "$app/vendor/dep/src" "$app/crates/helper/src"
  for crate in vendor/dep crates/helper; do
    printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' "${crate##*/}" >"$app/$crate/Cargo.toml"
    : >"$app/$crate/src/lib.rs"
  done
  printf '{"files":{},"package":null}\n' >"$app/vendor/dep/.cargo-checksum.json"
  expect_fail leaf build
  for file in orphan fake inc; do
    said "bin/build: rustfmt never reaches src/$file.rs, so bin/format never formats it" "build passed src/$file.rs, which no crate reaches"
  done
  said "bin/build: crate crates/helper is no workspace member, so bin/format, bin/lint and bin/build never reach it" \
    "build passed a crate outside the workspace"
  ! grep -qE "never reaches? (src/(nest|far|bin|inner|sys|after|rawafter|incl\.rs)|tests/|tools/)|vendor/|helper/src" "${LAST_LOG}" ||
    die "rust build failed a source a crate reaches, a vendored crate or a crate file by file"
  git -C "$app" add src/orphan.rs src/fake.rs
  rm -r "$app/src/orphan.rs" "$app/src/fake.rs" "$app/src/inc.rs" "$app/crates"
  : >"$app/src/incl.rs"
  expect_ok leaf build
  git -C "$app" rm -q --cached src/orphan.rs src/fake.rs
  printf '%s\n' '#[cfg(any())]' 'mod broken;' >>"$app/src/lib.rs"
  printf 'fn (\n' >"$app/src/broken.rs"
  expect_fail leaf build
  said "bin/build: cargo fmt could not read the module tree" "build hid that rustfmt could not parse a module"
  unsaid "never reaches" "build reported orphans from a module tree rustfmt never read"
}

run_sections modules
