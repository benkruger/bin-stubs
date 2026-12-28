#!/usr/bin/env bash

load seeds xcode

kit_plants() {
  local dir
  printf 'root = true\n' >"$1/.editorconfig"
  printf 'elsewhere files=2\n' >"$1/.ci-knobs"
  for dir in tests/lib bin/lib; do
    mkdir -p "$1/$dir"
    printf 'use strict;\n' >"$1/$dir/check.pl"
  done
  [ "$2" != javascript ] || printf '{}\n' | tee "$1/.c8rc" >"$1/.nycrc"
}

green_tally() {
  local app="$1" lang="$2" green="^bin/ci: gate green \([^)]*\) — [1-9][0-9]* passed — sentinel written\.$"
  grep -qE "$green" "${LAST_LOG}" || die "$lang did not count its passing tests on green"
  [ "$lang" = typescript ] || return 0
  FORCE_COLOR=1 expect_ok leaf "$app" "$lang" ci --force
  grep -qE "$green" "${LAST_LOG}" || die "$lang did not count its passing tests when Vitest prints in colour"
}

kit_checked() {
  ! grep -qE "\.editorconfig|\.ci-knobs|check\.pl|\.c8rc|\.nycrc" "${LAST_LOG}" || die "$2 failed a kit file or tool config"
  rm -rf "$1/.editorconfig" "$1/.ci-knobs" "$1/tests/lib" "$1/bin/lib" "$1/.c8rc" "$1/.nycrc"
}

lint_leaves_no_cache() {
  local app="$1" lang="$2"
  in_run "$WORK/lint-tmp" run_log forgetting env -u NODE_COMPILE_CACHE APP_DIR="$app" \
    "$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/lint" --all
  assert_rc 0 "$lang lint on a clean app"
  [ -z "$(left_in "$WORK/lint-tmp")" ] || die "$lang lint left temp files, a compile cache among them: $(left_in "$WORK/lint-tmp")"
}

notebook() {
  jq -n '{cells: [{cell_type: "code", execution_count: null, metadata: {}, outputs: [],
    source: ["import os\n", "x=1\n"]}], metadata: {language_info: {name: "python"}}, nbformat: 4,
    nbformat_minor: 5}' >"$1/notes.ipynb"
}

python_outside_tool() {
  local app="$1" module="$2" script="$3" stubs="$WORK/global-tools" tool
  shift 2
  cp "$app/pyproject.toml" "$WORK/pyproject.keep"
  cp "$app/uv.lock" "$WORK/uvlock.keep"
  perl -0pi -e 's/dev = \[[^]]*\]/dev = []/' "$app/pyproject.toml"
  expect_ok leaf "$app" python dependencies
  for tool in ruff mypy pytest; do
    saying "$stubs/$tool" 'exit 0'
  done
  PATH="$stubs:$PATH" expect_fail leaf "$app" python "$@"
  grep -q "No module named $module" "${LAST_LOG}" || die "python $script ran a $module outside the app's environment"
  mv "$WORK/pyproject.keep" "$app/pyproject.toml"
  mv "$WORK/uvlock.keep" "$app/uv.lock"
  expect_ok leaf "$app" python dependencies
}

rust_member() {
  local app="$1"
  shift
  cp "$app/Cargo.toml" "$WORK/cargo.keep"
  cp "$app/Cargo.lock" "$WORK/lock.keep"
  printf '\n[workspace]\nmembers = ["extra"]\n' >>"$app/Cargo.toml"
  mkdir -p "$app/extra/src"
  printf '[package]\nname = "extra"\nversion = "0.1.0"\nedition = "2021"\n' >"$app/extra/Cargo.toml"
  printf '%s\n' "$@" >"$app/extra/src/lib.rs"
  expect_ok leaf "$app" rust dependencies
}

rust_member_gone() {
  rm -r "$1/extra"
  mv "$WORK/cargo.keep" "$1/Cargo.toml"
  mv "$WORK/lock.keep" "$1/Cargo.lock"
}

ios_remote_packages() {
  local app="$1"
  swift_dependency "$WORK/SwiftDep"
  cp "$app/Package.swift" "$WORK/package.keep"
  perl -0pi -e "s|( *name: \"App\",\n)|\$1  dependencies: [.package(url: \"file://$WORK/SwiftDep\", from: \"1.0.0\")],\n|" "$app/Package.swift"
  grep -q 'dependencies: \[.package(url:' "$app/Package.swift" || die "ios dependency plant did not land"
  expect_fail leaf "$app" ios build
  grep -q "Package.resolved is missing" "${LAST_LOG}" || die "ios built a package whose remote packages were never resolved"
  cp "$app/Package.swift" "$WORK/package.oneline"
  perl -0pi -e 's|\.package\(url: |.package(\n        url: |' "$app/Package.swift"
  expect_fail leaf "$app" ios build
  grep -q "Package.resolved is missing" "${LAST_LOG}" || die "ios missed a remote package written across lines"
  perl -0pi -e 's|\.package\(\n *url: |.package(name: "SwiftDep", url: |' "$app/Package.swift"
  expect_fail leaf "$app" ios build
  grep -q "Package.resolved is missing" "${LAST_LOG}" || die "ios missed a remote package given a name"
  mv "$WORK/package.oneline" "$app/Package.swift"
  expect_ok leaf "$app" ios dependencies
  stale_pins "$app" "$app/Package.resolved" build
  cp "$app/Package.swift" "$WORK/package.pinned"
  perl -0pi -e 's|(\.package\(url: "file://[^"]*SwiftDep", from: "1\.0\.0"\))|$1, .package(url: "https://example.com/acme/Other.git", from: "1.0.0")|' \
    "$app/Package.swift"
  expect_fail leaf "$app" ios build
  grep -q "packages: other is not in Package.resolved" "${LAST_LOG}" || die "ios passed a package Package.resolved does not pin"
  mv "$WORK/package.pinned" "$app/Package.swift"
  printf 'public func dep() -> Int { 1 }\n' >"$WORK/SwiftDep/Sources/Dep/Dep.swift"
  git -C "$WORK/SwiftDep" -c user.email=dep@example.com -c user.name=dep commit -q -am "dep 1.1.0"
  git -C "$WORK/SwiftDep" tag 1.1.0
  perl -pi -e 's/from: "1\.0\.0"/from: "1.1.0"/' "$app/Package.swift"
  expect_fail leaf "$app" ios build
  grep -qi "resolved file" "${LAST_LOG}" || die "ios resolved packages itself during a build"
  mv "$WORK/package.keep" "$app/Package.swift"
}

cut_short() {
  local app="$1" tool="$2" when="$3" script="$4" stubs="$WORK/cut-short" home
  home="$(tmp_home "$app")"
  litter "${home%/*}"
  saying "$stubs/$tool" "case \"\$*\" in" "  $when ;;" 'esac' "exec \"$(command -v "$tool")\" \"\$@\""
  run_log alone env PATH="$stubs:$PATH" APP_DIR="$app" "${OWN_GROUP[@]}" \
    "$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/$script" "${@:5}"
  [ "$LAST_RC" -ne 0 ] || die "$lang $script passed a run cut short"
  [ ! -e "${home%/*}" ] || die "$lang $script left temp files when cut short: $(left_in "${home%/*}")"
}

rails_cut_short() {
  cut_short "$1" bundle '"exec rails zeitwerk:check" | "exec rails test "*) kill -INT 0; sleep 1; exit 130' "${@:2}"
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
  esac
}

shebang_scripts() {
  local app="$1" lang="$2" step
  [ "$lang" = python ] || return 0
  mkdir -p "$app/scripts" "$app/tools"
  printf '%s\n' '#!/usr/bin/env python3' 'def go() -> int:' '    return 1' >"$app/scripts/migrate"
  printf '%s\n' '#!/usr/bin/env python3' 'def go() -> int:' '    return 2' >"$app/tools/seed"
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
