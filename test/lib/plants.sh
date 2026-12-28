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
  mkdir -p "$stubs"
  for tool in ruff mypy pytest; do
    printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/$tool"
    chmod +x "$stubs/$tool"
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
  expect_ok leaf "$app" ios ci --changed --files
  expect_ok leaf "$app" ios dependencies
  cp "$app/Package.resolved" "$WORK/resolved.keep"
  perl -pi -e 's/("revision"\s*:\s*")[0-9a-f]+/${1}0000000000000000000000000000000000000000/' "$app/Package.resolved"
  expect_fail leaf "$app" ios build
  grep -q "not fetched at the versions Package.resolved pins" "${LAST_LOG}" ||
    die "ios built on checkouts Package.resolved does not pin"
  jq '{object: {pins: [.pins[] | {package: .identity, repositoryURL: .location, state: .state}]}, version: 1}' \
    "$WORK/resolved.keep" >"$app/Package.resolved"
  expect_ok leaf "$app" ios lint Sources/App/Add.swift
  perl -pi -e 's/("revision"\s*:\s*")[0-9a-f]+/${1}0000000000000000000000000000000000000000/' "$app/Package.resolved"
  expect_fail leaf "$app" ios lint Sources/App/Add.swift
  grep -q "not fetched at the versions Package.resolved pins" "${LAST_LOG}" ||
    die "ios passed checkouts a version 1 Package.resolved does not pin"
  mv "$WORK/resolved.keep" "$app/Package.resolved"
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

rails_cut_short() {
  local app="$1" script="$2" stubs="$WORK/cut-quiet/stubs" home
  shift 2
  mkdir -p "$stubs"
  home="$(tmp_home "$app")"
  litter "${home%/*}"
  cat >"$stubs/bundle" <<EOF
#!/usr/bin/env bash
case "\$*" in
  "exec rails zeitwerk:check" | "exec rails test "*)
    kill -INT 0
    sleep 1
    exit 130
    ;;
esac
exec "$(command -v bundle)" "\$@"
EOF
  chmod +x "$stubs/bundle"
  cp "$app/test/models/add_test.rb" "$WORK/add-test.keep"
  printf '\n' >>"$app/test/models/add_test.rb"
  run_log alone env PATH="$stubs:$PATH" APP_DIR="$app" \
    perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV" "$(git -C "$app" rev-parse --show-toplevel)/bin/_rails/$script" "$@"
  mv "$WORK/add-test.keep" "$app/test/models/add_test.rb"
  [ "$LAST_RC" -ne 0 ] || die "rails $script passed a run cut short"
  [ ! -e "${home%/*}" ] || die "rails $script left temp files when cut short: $(left_in "${home%/*}")"
}

rails_step_killed() {
  local app="$1" stubs="$WORK/killed-step/stubs" home
  mkdir -p "$stubs"
  home="$(tmp_home "$app")"
  litter "${home%/*}"
  cat >"$stubs/bundle" <<EOF
#!/usr/bin/env bash
case "\$*" in
  "exec rails zeitwerk:check")
    kill -KILL "\$PPID"
    exit 1
    ;;
  "exec rails test "*) exit 1 ;;
esac
exec "$(command -v bundle)" "\$@"
EOF
  chmod +x "$stubs/bundle"
  cp "$app/test/models/add_test.rb" "$WORK/add-test.keep"
  printf '\n' >>"$app/test/models/add_test.rb"
  run_log alone env PATH="$stubs:$PATH" APP_DIR="$app" "$(git -C "$app" rev-parse --show-toplevel)/bin/_rails/ci" --changed
  mv "$WORK/add-test.keep" "$app/test/models/add_test.rb"
  [ "$LAST_RC" -ne 0 ] || die "rails ci passed with its build step killed"
  grep -qF "step 'build' failed" "${LAST_LOG}" || die "rails ci did not report its killed build step"
  [ ! -e "${home%/*}" ] || die "rails ci left a killed step's temp files: $(left_in "${home%/*}")"
}

audit_on_skip() {
  local app="$1" lang="$2" stubs="$WORK/audit-stub" real words
  real="$(command -v npm)"
  expect_ok leaf "$app" "$lang" ci
  mkdir -p "$stubs"
  cat >"$stubs/npm" <<EOF
#!/usr/bin/env bash
if [ "\$1" = audit ] && [ -e "$stubs/slow" ]; then
  cat "$stubs/slow"
  exit 1
fi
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
  printf 'npm error network timeout at: https://example.com\n' >"$stubs/slow"
  cp "$app/README.md" "$WORK/readme.keep"
  printf '\nMore.\n' >>"$app/README.md"
  for words in "ci --changed" ci; do
    read -r -a words <<<"$words"
    PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" "${words[@]}"
    grep -q "the network did not answer npm audit" "${LAST_LOG}" || die "$lang ${words[*]} did not say the network did not answer"
  done
  mv "$WORK/readme.keep" "$app/README.md"
  rm "$stubs/offline" "$stubs/slow"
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
