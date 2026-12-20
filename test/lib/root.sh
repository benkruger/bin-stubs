#!/usr/bin/env bash

root_rust() {
  local app="$1" tool_body='pub fn tool() -> i32 { return  "text"; }'
  seed_of rust "$app"
  printf '\n[workspace]\nmembers = ["member"]\nexclude = ["tool"]\n' >>"$app/Cargo.toml"
  mkdir -p "$app/member/src" "$app/tool/src"
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' member >"$app/member/Cargo.toml"
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' tool >"$app/tool/Cargo.toml"
  printf 'pub fn member() -> i32 {\n    1\n}\n' >"$app/member/src/lib.rs"
  printf '%s\n' "$tool_body" >"$app/tool/src/lib.rs"
  expect_ok leaf "$app" rust dependencies
  expect_ok leaf "$app" rust format --all
  [ "$(cat "$app/tool/src/lib.rs")" = "$tool_body" ] || die "a root rust app's format rewrote a sibling app's file"
  expect_ok leaf "$app" rust format --check --all
  expect_ok leaf "$app" rust lint --all
  : >"$app/tool/src/stray.rs"
  expect_ok leaf "$app" rust build --all
  rm "$app/tool/src/stray.rs"
  printf 'pub fn member() -> i32 { 1 }\n' >"$app/member/src/lib.rs"
  expect_fail leaf "$app" rust format --check --all
  grep -q "member/src/lib.rs" "${LAST_LOG}" || die "a root rust app's format skipped its workspace member"
  printf 'pub fn member() -> i32 {\n    return 1;\n}\n' >"$app/member/src/lib.rs"
  expect_fail leaf "$app" rust lint --all
  grep -q "member/src/lib.rs" "${LAST_LOG}" || die "a root rust app's lint skipped its workspace member"
  grep -q "tool/src/lib.rs" "${LAST_LOG}" && die "a root rust app's lint checked a sibling app's file"
  printf 'pub fn member() -> i32 {\n    "text"\n}\n' >"$app/member/src/lib.rs"
  expect_fail leaf "$app" rust build --all
  grep -q "member/src/lib.rs" "${LAST_LOG}" || die "a root rust app's build skipped its workspace member"
  grep -q "tool/src/lib.rs" "${LAST_LOG}" && die "a root rust app's build checked a sibling app's file"
  return 0
}

root_section() {
  local lang="$1" repo app own ext loose lint_body build_body
  repo="$(new_repo)"
  keep "$repo"
  app="$repo"
  copy_dir "$HERE/../bin" "$repo/bin"
  if [ "$lang" = rust ]; then
    root_rust "$app"
    return 0
  fi
  case "$lang" in
    typescript | javascript)
      cp -cR "$TEMPLATE/$lang/." "$app" 2>/dev/null || cp -R "$TEMPLATE/$lang/." "$app"
      ;;
    rails)
      cp "$repo/.gitignore" "$WORK/root.gitignore"
      seed_of "$lang" "$app"
      cat "$WORK/root.gitignore" >>"$app/.gitignore"
      cp "$TEMPLATE/$lang/Gemfile.lock" "$app/Gemfile.lock"
      ;;
    python)
      seed_of "$lang" "$app"
      expect_ok leaf "$app" "$lang" dependencies
      ;;
    *) seed_of "$lang" "$app" ;;
  esac
  build_body=""
  case "$lang" in
    typescript | javascript)
      own=src ext=ts loose='export const loose = {a:1}' lint_body=$'const unused = 1;\nexport const kept = 2;'
      build_body='export const wrong: number = "text";'
      if [ "$lang" = javascript ]; then
        ext=js build_body='export const broken = (;'
      fi
      ;;
    python) own=src ext=py loose='x=1' lint_body='import os' build_body=$'def untyped(a):\n    return a' ;;
    rails) own=app/models ext=rb loose='loose=1' lint_body='loose = 1' build_body=$'class Wrong\nend' ;;
    ios)
      own=Sources/App ext=swift loose='let  spaced=1' lint_body='let Bad_Name = 1'
      build_body='let wrong: Int = "text"'
      ;;
  esac
  mkdir -p "$app/web"
  printf '{ "name": "web", "private": true }\n' >"$app/web/package.json"
  printf '%s\n' "$loose" >"$app/web/loose.$ext"
  printf '%s\n' "$lint_body" >"$app/web/lint.$ext"
  [ -z "$build_body" ] || printf '%s\n' "$build_body" >"$app/web/build.$ext"
  if [ "$lang" = typescript ]; then
    mkdir -p "$app/node_modules/@types/plant" "$app/node_modules/planted" "$WORK/node_modules/@types/above"
    printf 'declare const plantGlobal: number;\n' >"$app/node_modules/@types/plant/index.d.ts"
    printf 'declare const plantedGlobal: number;\n' >"$app/node_modules/planted/globals.d.ts"
    printf 'declare const aboveGlobal: number;\n' >"$WORK/node_modules/@types/above/index.d.ts"
    jq '.compilerOptions.types = ["plant", "planted/globals", "above"]' "$app/tsconfig.json" >"$WORK/tsconfig.plant"
    mv "$WORK/tsconfig.plant" "$app/tsconfig.json"
  fi
  run_log leaf "$app" "$lang" ci --changed --files
  assert_rc 0 "a root $lang app's ci --changed --files"
  grep -qxF "$(source_of "$lang")" "${LAST_LOG}" || die "a root $lang app's ci --changed left out its own file"
  grep -q "^web/" "${LAST_LOG}" && die "a root $lang app's ci --changed listed a sibling app's file"
  expect_ok leaf "$app" "$lang" format --all
  [ "$(cat "$app/web/loose.$ext")" = "$loose" ] || die "a root $lang app's format rewrote a sibling app's file"
  expect_ok leaf "$app" "$lang" format --check --all
  expect_ok leaf "$app" "$lang" lint --all
  if [ -n "$build_body" ]; then
    expect_ok leaf "$app" "$lang" build --all
    printf '%s\n' "$build_body" >"$app/$own/build.$ext"
    expect_fail leaf "$app" "$lang" build --all
    grep -qE "(^|[ /])$own/build.$ext" "${LAST_LOG}" || die "a root $lang app's build skipped its own file"
    grep -q "web/build" "${LAST_LOG}" && die "a root $lang app's build checked a sibling app's file"
    rm "$app/$own/build.$ext"
  fi
  case "$lang" in
    typescript | javascript)
      mkdir -p "$app/web/tests"
      printf 'throw new Error("a nested app test ran in the root app");\n' >"$app/web/tests/fail.test.$ext"
      printf '.worktrees/\n' >>"$app/.gitignore"
      mkdir -p "$app/.worktrees/feat/tests"
      printf 'throw new Error("a worktree test ran in the root app");\n' >"$app/.worktrees/feat/tests/fail.test.$ext"
      expect_ok leaf "$app" "$lang" test --all
      grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "a root $lang app's test did not hold its own source"
      rm -r "$app/web/tests" "$app/.worktrees"
      ;;
  esac
  printf '%s\n' "$lint_body" >"$app/$own/lint.$ext"
  expect_fail leaf "$app" "$lang" lint --all
  grep -q "$own/lint.$ext" "${LAST_LOG}" || die "a root $lang app's lint skipped its own file"
  grep -q "web/lint" "${LAST_LOG}" && die "a root $lang app's lint checked a sibling app's file"
  [ "$lang" != typescript ] || root_types "$app"
  return 0
}

root_types() {
  local app="$1" global
  for global in plantGlobal plantedGlobal aboveGlobal; do
    printf 'export const used: number = %s;\n' "$global" >"$app/src/uses.ts"
    expect_ok leaf "$app" typescript build --all
  done
  printf 'export const used: number = missingGlobal;\n' >"$app/src/uses.ts"
  expect_fail leaf "$app" typescript build --all
  grep -q "src/uses.ts.*missingGlobal" "${LAST_LOG}" || die "a root typescript app's build passed a name no type package declares"
  rm "$app/src/uses.ts"
  (cd "$app" && npm pkg set "scripts.build=find node_modules -maxdepth 2 -name 'bin-typescript-build.*'")
  expect_ok leaf "$app" typescript build --all
  grep -q "^node_modules/" "${LAST_LOG}" && die "a root typescript app's build made its scratch folder inside the app"
  mkdir -p "$WORK/leak-tmp/node_modules/@types/leak"
  printf 'declare const leakGlobal: number;\n' >"$WORK/leak-tmp/node_modules/@types/leak/index.d.ts"
  in_run "$WORK/leak-tmp" expect_ok leaf "$app" typescript build --all
  jq 'del(.compilerOptions.types)' "$app/tsconfig.json" >"$WORK/tsconfig.plant"
  mv "$WORK/tsconfig.plant" "$app/tsconfig.json"
  in_run "$WORK/leak-tmp" expect_ok leaf "$app" typescript build --all
  cp "$app/node_modules/typescript/package.json" "$WORK/typescript.keep"
  jq '.version = "5.9.3"' "$WORK/typescript.keep" >"$app/node_modules/typescript/package.json"
  in_run "$WORK/leak-tmp" expect_fail env FLOW_CHECKED_APP="$app" APP_DIR="$app" "$app/bin/_typescript/build" --all
  grep -qF "bin/build: $WORK/leak-tmp/node_modules/@types would add its type packages to this check" "${LAST_LOG}" ||
    die "a root typescript app's build let type packages above its temp folder into the type check"
  jq '.compilerOptions.types = []' "$app/tsconfig.json" >"$WORK/tsconfig.plant"
  mv "$WORK/tsconfig.plant" "$app/tsconfig.json"
  in_run "$WORK/leak-tmp" expect_ok env FLOW_CHECKED_APP="$app" APP_DIR="$app" "$app/bin/_typescript/build" --all
  cp "$WORK/typescript.keep" "$app/node_modules/typescript/package.json"
  return 0
}

test_root_js() {
  say "a root JavaScript app's build leaves its sibling apps out"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$HERE/../bin" "$repo/bin"
  node --version | sed 's/^v//' >"$repo/.nvmrc"
  printf '{ "name": "root", "private": true, "type": "module" }\n' >"$repo/package.json"
  (cd "$repo" && npm pkg set "packageManager=npm@$(npm --version)")
  stub_npm_install "$repo"
  mkdir -p "$repo/src" "$repo/web"
  printf 'export const ok = 1;\n' >"$repo/src/ok.js"
  printf '{ "name": "web", "private": true }\n' >"$repo/web/package.json"
  printf 'export const broken = (;\n' >"$repo/web/broken.js"
  expect_ok "$repo/bin/_javascript/build" --all
  printf 'export const broken = (;\n' >"$repo/src/broken.js"
  expect_fail "$repo/bin/_javascript/build" --all
  grep -q "src/broken.js:1" "${LAST_LOG}" || die "the root app's build skipped its own file"
  grep -q "web/broken.js" "${LAST_LOG}" && die "the root app's build checked a sibling app's file"
  return 0
}

root_changed() {
  local lang="$1" repo
  say "a root $lang app's ci --changed leaves its sibling apps out"
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$HERE/../bin" "$repo/bin"
  mkdir -p "$repo/src" "$repo/web"
  if [ "$lang" = rust ]; then
    printf '[package]\nname = "root"\nversion = "0.1.0"\nedition = "2021"\n' >"$repo/Cargo.toml"
    printf 'pub fn one() -> i32 {\n    1\n}\n' >"$repo/src/lib.rs"
  else
    printf '// swift-tools-version:5.9\nimport PackageDescription\n\nlet package = Package(name: "Root")\n' \
      >"$repo/Package.swift"
  fi
  printf '{ "name": "web", "private": true }\n' >"$repo/web/package.json"
  printf 'export const web = 1;\n' >"$repo/web/web.js"
  run_log "$repo/bin/_$lang/ci" --changed --files
  ! grep -q "^web/" "${LAST_LOG}" || die "a root $lang app's ci --changed listed a sibling app's file"
  grep -qxE "src/lib.rs|Package.swift" "${LAST_LOG}" || die "a root $lang app's ci --changed left out its own file"
}

test_rust_root_changed() { root_changed rust; }
test_ios_root_changed() { root_changed ios; }

test_root_shell() {
  say "a root shell app's scripts leave its sibling apps out"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$HERE/../bin" "$repo/bin"
  mkdir -p "$repo/test" "$repo/web"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo ok' >"$repo/test/run"
  chmod +x "$repo/test/run"
  printf '{ "name": "web", "private": true }\n' >"$repo/web/package.json"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" 'if true;then' 'echo   x' 'fi' >"$repo/web/loose.sh"
  cp "$repo/web/loose.sh" "$WORK/root-shell-loose.sh"
  run_log "$repo/bin/_shell/ci" --changed --files
  assert_rc 0 "the root shell app's ci --changed --files"
  grep -qx "test/run" "${LAST_LOG}" || die "the root shell app's ci --changed left out its own file"
  grep -q "web/" "${LAST_LOG}" && die "the root shell app's ci --changed listed a sibling app's file"
  expect_ok "$repo/bin/_shell/lint" --all
  expect_ok "$repo/bin/_shell/format" --check --all
  expect_ok "$repo/bin/_shell/format" --all
  cmp -s "$repo/web/loose.sh" "$WORK/root-shell-loose.sh" || die "the root shell app's format rewrote a sibling app's file"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/loose.sh"
  expect_fail "$repo/bin/_shell/lint" --all
  grep -q "In loose.sh line 2" "${LAST_LOG}" || die "the root shell app's lint skipped its own file"
  grep -q "web/loose.sh" "${LAST_LOG}" && die "the root shell app's lint checked a sibling app's file"
  rm "$repo/loose.sh"
  printf '%s\n' 'if then' >"$repo/web/broken.sh"
  expect_ok "$repo/bin/_shell/build"
  printf '%s\n' 'if then' >"$repo/broken.sh"
  expect_fail "$repo/bin/_shell/build"
  grep -q "^broken.sh: line 1" "${LAST_LOG}" || die "the root shell app's build skipped its own file"
  grep -q "web/broken.sh" "${LAST_LOG}" && die "the root shell app's build checked a sibling app's file"
  rm "$repo/broken.sh" "$repo/web/broken.sh"
  mkdir -p "$repo/tools" "$repo/sh/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/sh/test/run"
  chmod +x "$repo/sh/test/run"
  printf '%s\n' 'if true;then' 'echo   x' 'fi' >"$repo/tools/x.sh"
  cp "$repo/tools/x.sh" "$repo/sh/x.sh"
  for path in tools sh; do
    expect_fail "$repo/bin/format" --check "$path"
    assert_eq "$(grep -c '^+++ ' "${LAST_LOG}")" 1 "the diffs bin/format --check $path printed"
    assert_eq "$(row_of suite "$(summary)")" "SKIP" "the repo suite given a shell app's folder with no Markdown"
  done
  for path in tools sh; do
    printf '#Heading\n' >"$repo/$path/README.md"
    expect_fail "$repo/bin/format" --check "$path"
    assert_eq "$(grep -c '^+++ ' "${LAST_LOG}")" 1 "the diffs bin/format --check $path printed beside Markdown"
    assert_eq "$(row_of suite "$(summary)")" "PASS" "the repo suite given a shell app's folder with Markdown"
  done
  expect_ok "$repo/bin/format" sh tools
  for path in tools sh; do
    grep -qx "# Heading" "$repo/$path/README.md" || die "bin/format $path left its Markdown unformatted"
    grep -qx "if true; then" "$repo/$path/x.sh" || die "bin/format $path left its script unformatted"
  done
  printf '%s\n' '#!/bin/bash-static' 'if true;then' 'echo   x' 'fi' >"$repo/sh/odd"
  expect_fail "$repo/bin/format" --check sh
  assert_eq "$(grep -c '^+++ ' "${LAST_LOG}")" 1 "the diffs bin/format --check printed for a script whose shebang names bash-static"
  mv "$repo/.gitattributes" "$WORK/root-shell.gitattributes"
  run_log "$repo/bin/_shell/test"
  assert_rc 1 "a root shell app's test with a source and no twin"
  grep -qxF "bin/test: no mirrored test for tools/x.sh → test/tools/x_test.sh" "${LAST_LOG}" ||
    die "the root shell app's test passed a source with no twin"
  grep -qF "no mirrored test for bin/_dispatch" "${LAST_LOG}" || die "the root shell app's test passed bin/ unmarked"
  mv "$WORK/root-shell.gitattributes" "$repo/.gitattributes"
  run_log "$repo/bin/_shell/test"
  grep -qF "no mirrored test for bin/" "${LAST_LOG}" && die "the root shell app's test asked for twins of vendored bin/"
  mkdir -p "$repo/test/tools"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/test/tools/x_test.sh"
  chmod +x "$repo/test/tools/x_test.sh"
  expect_ok "$repo/bin/_shell/test"
  grep -qxF "bin/test: 1 passed" "${LAST_LOG}" || die "the root shell app's test did not run its twin"
}
