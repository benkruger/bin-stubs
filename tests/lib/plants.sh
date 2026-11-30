#!/usr/bin/env bash

kit_plants() {
  mkdir -p "$1/tests/lib"
  printf 'root = true\n' >"$1/.editorconfig"
  printf 'use strict;\n' >"$1/tests/lib/check.pl"
  [ "$2" != javascript ] || printf '{}\n' | tee "$1/.c8rc" >"$1/.nycrc"
}

green_tally() {
  local app="$1" lang="$2" green="^bin/ci: gate green \([^)]*\) — [1-9][0-9]* passed — sentinel written\.$"
  [ "$lang" != shell ] || return 0
  grep -qE "$green" "${LAST_LOG}" || die "$lang did not count its passing tests on green"
  [ "$lang" = typescript ] || return 0
  FORCE_COLOR=1 expect_ok leaf "$app" "$lang" ci --force
  grep -qE "$green" "${LAST_LOG}" || die "$lang did not count its passing tests when Vitest prints in colour"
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

audit_on_skip() {
  local app="$1" lang="$2" stubs="$WORK/audit-stub" real
  real="$(command -v npm)"
  expect_ok leaf "$app" "$lang" ci
  mkdir -p "$stubs"
  cat >"$stubs/npm" <<EOF
#!/usr/bin/env bash
if [ "\$1" = audit ] && [ -e "$stubs/offline" ]; then
  echo "npm error audit endpoint returned an error"
  exit 1
fi
if [ "\$1" = audit ]; then
  echo "lodash  <=4.17.20  Prototype Pollution"
  echo "1 moderate severity vulnerability"
  exit 1
fi
exec "$real" "\$@"
EOF
  chmod +x "$stubs/npm"
  PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" ci
  grep -q "npm audit found a moderate or worse advisory" "${LAST_LOG}" ||
    die "$lang ci kept an unchanged tree's pass past a new advisory"
  : >"$stubs/offline"
  PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" ci
  grep -q "npm audit could not run" "${LAST_LOG}" || die "$lang ci called a failed npm audit an advisory"
  rm "$stubs/offline"
}

env_overrides() {
  local app="$1" lang="$2"
  case "$lang" in
    python)
      PYTEST_ADDOPTS=--no-cov expect_ok leaf "$app" "$lang" test --all
      grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang test let PYTEST_ADDOPTS reach pytest"
      ;;
    rails)
      printf 'loose = 1\n' >"$app/app/models/loose.rb"
      RUBOCOP_OPTS="--only Lint/Syntax" expect_fail leaf "$app" "$lang" lint app/models/loose.rb
      grep -q "app/models/loose.rb" "${LAST_LOG}" || die "$lang lint let RUBOCOP_OPTS narrow RuboCop"
      rm "$app/app/models/loose.rb"
      ;;
    rust)
      RUSTFLAGS="-A warnings" expect_fail leaf "$app" "$lang" lint
      grep -qxF "bin/lint: RUSTFLAGS turns lints off with -A, --allow or --cap-lints; unset it" "${LAST_LOG}" ||
        die "$lang lint ran with RUSTFLAGS that turn lints off"
      ;;
  esac
}

shebang_scripts() {
  local app="$1" lang="$2" step
  [ "$lang" = python ] || return 0
  mkdir -p "$app/scripts" "$app/tools"
  printf '%s\n' '#!/usr/bin/env python3' 'def go() -> int:' '    return 1' >"$app/scripts/migrate"
  printf '%s\n' '#!/usr/bin/env python3' 'def go() -> int:' '    return 2' >"$app/tools/seed"
  printf '#!/usr/bin/env python3\n\000PK\n' >"$app/tools/tool.pyz"
  expect_ok leaf "$app" "$lang" build
  rm -r "$app/tools"
  printf '%s\n' '#!/usr/bin/env python3' 'import os' 'def run(a):' '    return a' >"$app/scripts/deploy"
  for step in "format --check --all" "lint --all" build; do
    read -r -a words <<<"$step"
    expect_fail leaf "$app" "$lang" "${words[@]}"
    grep -q "scripts/deploy" "${LAST_LOG}" || die "$lang $step skipped a script known by its shebang"
  done
  grep -q "scripts/deploy:3: error: Function is missing a type annotation" "${LAST_LOG}" ||
    die "$lang build left a script known by its shebang to no type check"
  printf '%s\n' '#!/usr/bin/env python3' 'def run(' >"$app/scripts/deploy"
  expect_fail leaf "$app" "$lang" build
  grep -q "scripts/deploy" "${LAST_LOG}" || die "$lang build compiled no script known by its shebang"
  rm -r "$app/scripts"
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
