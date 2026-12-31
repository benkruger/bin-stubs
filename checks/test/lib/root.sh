#!/usr/bin/env bash

load node_files seeds svelte_plants

root_rust() {
  local app="$1" tool_body='pub fn tool() -> i32 { return  "text"; }'
  seed_of rust "$app"
  printf '\n[workspace]\nmembers = ["member"]\nexclude = ["tool"]\n' >>"$app/Cargo.toml"
  mkdir -p "$app/member/src" "$app/tool/src"
  add_app "$app/tool" rust
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' member >"$app/member/Cargo.toml"
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' tool >"$app/tool/Cargo.toml"
  printf 'pub fn member() -> i32 {\n    1\n}\n' >"$app/member/src/lib.rs"
  printf '%s\n' "$tool_body" >"$app/tool/src/lib.rs"
  expect_ok leaf "$app" rust dependencies
  [ "$(cat "$app/tool/src/lib.rs")" = "$tool_body" ] || die "a root rust app's format rewrote a sibling app's file"
  expect_ok leaf "$app" rust format
  expect_ok leaf "$app" rust lint
  : >"$app/tool/src/stray.rs"
  expect_ok leaf "$app" rust build
  rm "$app/tool/src/stray.rs"
  printf 'pub fn member() -> i32 { 1 }\n' >"$app/member/src/lib.rs"
  expect_fail leaf "$app" rust format
  grep -q "member/src/lib.rs" "${LAST_LOG}" || die "a root rust app's format skipped its workspace member"
  printf 'pub fn member() -> i32 {\n    return 1;\n}\n' >"$app/member/src/lib.rs"
  expect_fail leaf "$app" rust lint
  grep -q "member/src/lib.rs" "${LAST_LOG}" || die "a root rust app's lint skipped its workspace member"
  grep -q "tool/src/lib.rs" "${LAST_LOG}" && die "a root rust app's lint checked a sibling app's file"
  printf 'pub fn member() -> i32 {\n    "text"\n}\n' >"$app/member/src/lib.rs"
  expect_fail leaf "$app" rust build
  grep -q "member/src/lib.rs" "${LAST_LOG}" || die "a root rust app's build skipped its workspace member"
  grep -q "tool/src/lib.rs" "${LAST_LOG}" && die "a root rust app's build checked a sibling app's file"
  return 0
}

root_section() {
  local lang="$1" repo app own ext loose lint_body build_body
  repo="$(new_repo)"
  keep "$repo"
  app="$repo"
  copy_bin "$repo"
  if [ "$lang" = rust ]; then
    root_rust "$app"
    return 0
  fi
  cp "$repo/.gitignore" "$WORK/root.gitignore"
  seed_of "$lang" "$app"
  [ "$lang" != rails ] || cat "$WORK/root.gitignore" >>"$app/.gitignore"
  installed "$lang" "$app"
  case "$lang" in
    svelte)
      own=src ext=svelte loose='<p>{1+1}</p>' build_body='<img src="a.png" />'
      lint_body=$'<script>\n  const unused = 1;\n</script>\n\n<p>Hi</p>'
      ;;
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
  add_app "$app/web" "$lang"
  printf '{ "name": "web", "private": true }\n' >"$app/web/package.json"
  printf '%s\n' "$loose" >"$app/web/loose.$ext"
  printf '%s\n' "$lint_body" >"$app/web/lint.$ext"
  printf '%s\n' "$build_body" >"$app/web/build.$ext"
  if [ "$lang" = typescript ]; then
    mkdir -p "$app/node_modules/@types/plant" "$app/node_modules/planted"
    printf 'declare const plantGlobal: number;\n' >"$app/node_modules/@types/plant/index.d.ts"
    printf 'declare const plantedGlobal: number;\n' >"$app/node_modules/planted/globals.d.ts"
    jq '.compilerOptions.types = ["plant", "planted/globals"]' "$app/tsconfig.json" >"$WORK/tsconfig.plant"
    mv "$WORK/tsconfig.plant" "$app/tsconfig.json"
  fi
  expect_ok leaf "$app" "$lang" format --fix
  [ "$(cat "$app/web/loose.$ext")" = "$loose" ] || die "a root $lang app's format rewrote a sibling app's file"
  expect_ok leaf "$app" "$lang" format
  expect_ok leaf "$app" "$lang" lint
  expect_ok leaf "$app" "$lang" build
  printf '%s\n' "$build_body" >"$app/$own/build.$ext"
  expect_fail leaf "$app" "$lang" build
  grep -qE "(^|[ \"/])$own/build.$ext" "${LAST_LOG}" || die "a root $lang app's build skipped its own file"
  grep -q "web/build" "${LAST_LOG}" && die "a root $lang app's build checked a sibling app's file"
  rm "$app/$own/build.$ext"
  case "$lang" in
    typescript | javascript | svelte)
      [ "$lang" != svelte ] || ext=js
      mkdir -p "$app/web/tests"
      printf 'throw new Error("a nested app test ran in the root app");\n' >"$app/web/tests/fail.test.$ext"
      printf '.worktrees/\n' >>"$app/.gitignore"
      mkdir -p "$app/.worktrees/feat/tests"
      printf 'throw new Error("a worktree test ran in the root app");\n' >"$app/.worktrees/feat/tests/fail.test.$ext"
      expect_ok leaf "$app" "$lang" test
      grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "a root $lang app's test did not hold its own source"
      rm -r "$app/web/tests" "$app/.worktrees"
      [ "$lang" != svelte ] || ext=svelte
      ;;
  esac
  printf '%s\n' "$lint_body" >"$app/$own/lint.$ext"
  expect_fail leaf "$app" "$lang" lint
  grep -q "$own/lint.$ext" "${LAST_LOG}" || die "a root $lang app's lint skipped its own file"
  grep -q "web/lint" "${LAST_LOG}" && die "a root $lang app's lint checked a sibling app's file"
  [ "$lang" != typescript ] || root_types "$app"
  [ "$lang" != svelte ] || svelte_root_types "$app"
}

root_types() {
  local app="$1" global
  for global in plantGlobal plantedGlobal; do
    printf 'export const used: number = %s;\n' "$global" >"$app/src/uses.ts"
    expect_ok leaf "$app" typescript build
  done
  printf 'export const used: number = missingGlobal;\n' >"$app/src/uses.ts"
  expect_fail leaf "$app" typescript build
  grep -q "src/uses.ts.*missingGlobal" "${LAST_LOG}" || die "a root typescript app's build passed a name no type package declares"
  rm "$app/src/uses.ts"
  incremental_configs "$app" typescript
  (cd "$app" && npm pkg set "scripts.build=find node_modules -maxdepth 2 -name 'bin-typescript-build.*'")
  expect_ok leaf "$app" typescript build
  grep -q "^node_modules/" "${LAST_LOG}" && die "a root typescript app's build made its scratch folder inside the app"
  mkdir -p "$WORK/leak-tmp/node_modules/@types/leak"
  printf 'declare const leakGlobal: number;\n' >"$WORK/leak-tmp/node_modules/@types/leak/index.d.ts"
  in_run "$WORK/leak-tmp" expect_ok leaf "$app" typescript build
  jq 'del(.compilerOptions.types)' "$app/tsconfig.json" >"$WORK/tsconfig.plant"
  mv "$WORK/tsconfig.plant" "$app/tsconfig.json"
  in_run "$WORK/leak-tmp" expect_ok leaf "$app" typescript build
}
