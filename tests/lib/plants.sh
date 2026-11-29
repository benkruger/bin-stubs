#!/usr/bin/env bash

kit_plants() {
  mkdir -p "$1/tests/lib"
  printf 'root = true\n' >"$1/.editorconfig"
  printf 'use strict;\n' >"$1/tests/lib/check.pl"
  [ "$2" != javascript ] || printf '{}\n' | tee "$1/.c8rc" >"$1/.nycrc"
}

kit_checked() {
  ! grep -qE "\.editorconfig|check\.pl|\.c8rc|\.nycrc" "${LAST_LOG}" || die "$2 failed a kit file or tool config"
  rm -rf "$1/.editorconfig" "$1/tests/lib" "$1/.c8rc" "$1/.nycrc"
}

old_biome() {
  cat >"$1" <<'EOF'
{
  "$schema": "https://biomejs.dev/schemas/2.0.0/schema.json",
  "formatter": {
    "indentStyle": "space"
  }
}
EOF
}

biome_migrations() {
  local app="$1" name
  grep -q "schemas/2.0.0" "$app/biome.json" && die "javascript bin/dependencies left biome.json on an older Biome"
  mv "$app/biome.json" "$WORK/biome.keep"
  expect_ok leaf "$app" javascript dependencies
  for name in .biome.json .biome.jsonc; do
    old_biome "$app/$name"
    expect_ok leaf "$app" javascript dependencies
    grep -q "schemas/2.0.0" "$app/$name" && die "javascript bin/dependencies left $name on an older Biome"
    rm "$app/$name"
  done
  mv "$WORK/biome.keep" "$app/biome.json"
}

module_tree() {
  local app="$1" lang="$2"
  case "$lang" in
    rust)
      cp "$app/src/lib.rs" "$WORK/lib.keep"
      cp "$app/Cargo.toml" "$WORK/cargo.keep"
      mkdir -p "$app/src/nest/inline" "$app/src/bin" "$app/tests" "$app/src/sys" "$app/tools"
      printf '%s\n' '' 'mod nest;' '#[path = "far/away.rs"]' 'mod away;' 'mod inner {' '    mod leaf;' '}' \
        'pub const NOTE: &str = "mod fake;";' "pub const QUOTE: char = '\"';" 'pub const URL: &str = "https://example.com";' \
        'mod after;' 'pub const DIR: &str = r"C:\";' 'mod rawafter;' '#[cfg_attr(unix, path = "sys/unix.rs")]' \
        '#[cfg_attr(windows, path = "sys/windows.rs")]' 'mod sys;' 'mod incl;' >>"$app/src/lib.rs"
      printf '%s\n' '' '[[bin]]' '"name" = "quoted"' '"path" = "tools/quoted.rs"' >>"$app/Cargo.toml"
      printf '%s\n' 'mod deep;' 'mod inline {' '    #[path = "x.rs"]' '    mod y;' '}' >"$app/src/nest.rs"
      : >"$app/src/nest/deep.rs"
      : >"$app/src/nest/inline/x.rs"
      mkdir -p "$app/src/far" "$app/src/inner"
      printf 'mod sib;\n' >"$app/src/far/away.rs"
      : >"$app/src/far/sib.rs"
      : >"$app/src/inner/leaf.rs"
      : >"$app/src/after.rs"
      : >"$app/src/rawafter.rs"
      : >"$app/src/sys/unix.rs"
      : >"$app/src/sys/windows.rs"
      printf '%s\n' 'pub const INC: &str = include!("inc.rs");' >"$app/src/incl.rs"
      printf '"inc"\n' >"$app/src/inc.rs"
      printf 'fn main() {}\n' >"$app/src/bin/tool.rs"
      printf 'fn main() {}\n' >"$app/tools/quoted.rs"
      : >"$app/tests/smoke.rs"
      : >"$app/src/orphan.rs"
      : >"$app/src/fake.rs"
      mkdir -p "$app/vendor/dep/src" "$app/crates/helper/src"
      for crate in vendor/dep crates/helper; do
        printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' "${crate##*/}" >"$app/$crate/Cargo.toml"
        : >"$app/$crate/src/lib.rs"
      done
      printf '{"files":{},"package":null}\n' >"$app/vendor/dep/.cargo-checksum.json"
      expect_fail leaf "$app" "$lang" build
      for file in orphan fake inc; do
        grep -qxF "bin/build: rustfmt never reaches src/$file.rs, so bin/format never formats it" \
          "${LAST_LOG}" || die "$lang build passed src/$file.rs, which no crate reaches"
      done
      grep -qxF "bin/build: crate crates/helper is no workspace member, so bin/format, bin/lint and bin/build never reach it" \
        "${LAST_LOG}" || die "$lang build passed a crate outside the workspace"
      grep -qE "never reaches? (src/(nest|far|bin|inner|sys|after|rawafter|incl\.rs)|tests/|tools/)|vendor/|helper/src" \
        "${LAST_LOG}" && die "$lang build failed a source a crate reaches, a vendored crate or a crate file by file"
      git -C "$app" add src/orphan.rs src/fake.rs
      rm -r "$app/src/orphan.rs" "$app/src/fake.rs" "$app/src/inc.rs" "$app/crates"
      : >"$app/src/incl.rs"
      expect_ok leaf "$app" "$lang" build
      git -C "$app" rm -q --cached src/orphan.rs src/fake.rs
      printf '%s\n' '#[cfg(any())]' 'mod broken;' >>"$app/src/lib.rs"
      printf 'fn (\n' >"$app/src/broken.rs"
      expect_fail leaf "$app" "$lang" build
      grep -qxF "bin/build: cargo fmt could not read the module tree" "${LAST_LOG}" ||
        die "$lang build hid that rustfmt could not parse a module"
      grep -qF "never reaches" "${LAST_LOG}" && die "$lang build reported orphans from a module tree rustfmt never read"
      mv "$WORK/lib.keep" "$app/src/lib.rs"
      mv "$WORK/cargo.keep" "$app/Cargo.toml"
      rm -r "$app/src/nest" "$app/src/nest.rs" "$app/src/far" "$app/src/inner" "$app/src/bin" "$app/tests/smoke.rs" \
        "$app/src/sys" "$app/src/after.rs" "$app/src/rawafter.rs" "$app/src/incl.rs" "$app/src/broken.rs" "$app/tools" \
        "$app/vendor"
      ;;
  esac
}
