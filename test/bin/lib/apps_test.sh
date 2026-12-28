#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language node_sources seeds survey

test_app_language() {
  say "the dispatcher tells each app's language by its manifest"
  local spec dir file parts files
  # shellcheck source=../../bin/lib/apps.sh
  . "$BIN_STUBS/bin/lib/apps.sh"
  for spec in "rails Gemfile" "rust Cargo.toml" "ios Package.swift" "ios App.xcodeproj" "python pyproject.toml" \
    "typescript package.json tsconfig.json" "javascript package.json" "shell test/run" \
    "ios App.xcodeproj Gemfile" "ios Package.swift Gemfile" "ios App.xcworkspace Gemfile" \
    "typescript package.json tsconfig.json Gemfile" "javascript package.json Gemfile" \
    "rails package.json Gemfile config/application.rb" "python pyproject.toml Gemfile" "rust Cargo.toml Gemfile" \
    "rails package.json Gemfile test/dummy/config/application.rb"; do
    read -r -a parts <<<"$spec"
    files=("${parts[@]:1}")
    dir="$(mktemp -d "$WORK/app.XXXXXX")"
    for file in "${files[@]}"; do
      case "$file" in
        *.xcodeproj | *.xcworkspace) mkdir -p "$dir/$file" ;;
        test/run)
          mkdir -p "$dir/test"
          printf '#!/usr/bin/env bash\n' >"$dir/test/run"
          chmod +x "$dir/test/run"
          ;;
        */*)
          mkdir -p "$dir/${file%/*}"
          : >"$dir/$file"
          ;;
        *) : >"$dir/$file" ;;
      esac
    done
    is_app_dir "$dir" || die "a folder with ${files[*]} is not an app"
    assert_eq "$(app_language "$dir")" "${parts[0]}" "the language of a folder with ${files[*]}"
  done
  svelte_apps
  dir="$(mktemp -d "$WORK/app.XXXXXX")"
  is_app_dir "$dir" && die "an empty folder counts as an app"
  app_language "$dir" && die "an empty folder has a language"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  printf '%s\n' '[package]' 'name = "root"' '' '[workspace]' 'members = [' '  "core",' "  'tools/*'," '  "c*",' ']' >"$dir/Cargo.toml"
  for file in core cli other; do
    mkdir -p "$dir/$file"
    printf '[package]\nname = "%s"\n' "$file" >"$dir/$file/Cargo.toml"
  done
  is_app_dir "$dir/core" && die "a member of the root's Cargo workspace counts as its own app"
  app_language "$dir/core" && die "a member of the root's Cargo workspace has its own language"
  is_app_dir "$dir/cli/" && die "a member the root's Cargo workspace names with a star counts as its own app"
  is_app_dir "$dir/other" || die "a crate outside the root's workspace is not an app"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  printf '%s\n' '[package]' 'name = "root"' '' '[dependencies]' 'inline = { path = "inline" }' '' \
    '[dependencies.tabled]' 'path = "./tabled/"' '' '[workspace]' >"$dir/Cargo.toml"
  for file in inline tabled deep other; do
    mkdir -p "$dir/$file"
    printf '[package]\nname = "%s"\n' "$file" >"$dir/$file/Cargo.toml"
  done
  printf '\n[dev-dependencies]\ndeep = { path = "../deep" }\n' >>"$dir/tabled/Cargo.toml"
  for file in inline tabled deep; do
    is_app_dir "$dir/$file" && die "a path dependency of the root's workspace counts as its own app: $file"
  done
  is_app_dir "$dir/other" || die "a crate nothing in the root's workspace names is not an app"
}

root_language() {
  assert_eq "$(app_language "$repo" || echo none)" "$1" "the root's language, $2"
}

test_settings_root() {
  say "a root manifest that only holds settings is not an app"
  local repo
  # shellcheck source=../../bin/lib/apps.sh
  . "$BIN_STUBS/bin/lib/apps.sh"
  repo="$(new_repo)"
  keep "$repo"
  survey_put "$repo" package.json pyproject.toml eslint.config.js vitest.setup.ts gulpfile.js .github/scripts/x.js
  root_language python "with no other app"
  survey_put "$repo" api/pyproject.toml api/src/add.py web/package.json web/src/index.ts docs/notes.md
  root_language none "beside two apps and with settings alone"
  is_app_dir "$repo" && die "a root that only holds settings counts as an app"
  survey_put "$repo" src/index.js
  root_language javascript "with JavaScript of its own beside a settings-only pyproject.toml"
  rm -r "$repo/src"
  survey_put "$repo" packages/ui/src/index.ts
  root_language javascript "with code in a folder that is no app"
  rm -r "$repo/packages"
  survey_put "$repo" server.js
  root_language javascript "with a script of its own beside its settings"
  rm "$repo/server.js"
  survey_put "$repo" main.py
  root_language python "with a script of its own"
  rm "$repo/main.py"
  survey_put "$repo" build/made.py
  printf 'build/\n' >>"$repo/.gitignore"
  root_language none "with only a file git ignores"
  survey_put "$repo" test/run
  chmod +x "$repo/test/run"
  root_language shell "with settings and a test/run"
}

test_settings_root_ci() {
  say "bin/ci runs the apps beside a root that only holds settings, and the survey says so"
  local repo
  survey_stubs
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  printf '[tool.ruff]\nline-length = 100\n' >"$repo/pyproject.toml"
  mkdir -p "$repo/tool/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/tool/test/run"
  chmod +x "$repo/tool/test/run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of tool "$(summary)")" "PASS" "the app beside a root that only holds settings"
  grep -q "^  root " "${LAST_LOG}" && die "bin/ci ran a root that only holds settings"
  : >"$repo/poetry.lock"
  survey "$repo"
  assert_eq "$(survey_part apps)" "tool: shell" "the apps beside a root that only holds settings"
  assert_eq "$(survey_part "manifests bin/ci would not run")" \
    "pyproject.toml: holds settings and packages for the apps below it, and is not an app itself" "the root's manifest"
  assert_eq "$(survey_part "files an app's scripts do not use")" \
    "stop root: poetry.lock: a package manager the python scripts do not use" "the root's lockfile"
}

test_cargo_workspace() {
  say "a Cargo workspace is read past its comments"
  local dir crate
  # shellcheck source=../../bin/lib/apps.sh
  . "$BIN_STUBS/bin/lib/apps.sh"
  dir="$(mktemp -d "$WORK/workspace.XXXXXX")"
  for crate in one two named multi was; do
    mkdir "$dir/$crate"
    printf '[package]\nname = "%s"\n' "$crate" >"$dir/$crate/Cargo.toml"
  done
  printf '%s\n' '[workspace] # every crate' 'members = [' '  "one", # the [first] one' '  "two",' '  # "was",' ']' >"$dir/Cargo.toml"
  printf '%s\n' '[package]' 'name = "two"' '[dependencies]' \
    'named = { version = "1", path = "../named" }' '# was = { path = "../was" }' '[dependencies.multi] # near' 'path = "../multi"' >"$dir/two/Cargo.toml"
  for crate in one two named multi; do
    is_app_dir "$dir/$crate" && die "a crate of a commented Cargo workspace counts as its own app: $crate"
  done
  is_app_dir "$dir/was" || die "a crate only a comment names is not an app"
  (cd "$dir" && PATH="/usr/bin:/bin" workspace_member one) || die "the workspace check needs more than perl"
}

root_settings() {
  local app="$1" lang="$2" name settings ext=js
  [ "$lang" != typescript ] || ext=ts
  settings=(.prettierrc.js app.config.js karma.conf.js vitest.setup.ts vitest-setup.js vitest.workspace.js next-env.d.ts
    gulpfile.js .storybook/main.js packages/ui/vite.config.js knexfile.js webpack.common.js codegen.ts
    plopfile.js jest-setup.js jest.polyfills.js packages/ui/webpack.prod.js
    src/setupTests.js src/setupTests.ts packages/ui/src/setupTests.js config/webpack.config.js config/jest.config.cjs
    config/paths.config.mjs config/vite.config.ts packages/ui/config/webpack.config.js)
  mkdir -p "$app/.storybook" "$app/packages/ui/src" "$app/packages/ui/config" "$app/config"
  printf '{ "name": "ui", "private": true }\n' >"$app/packages/ui/package.json"
  for name in "${settings[@]}"; do
    printf 'export {};\n' >"$app/$name"
  done
  holds_sources "$app" "$lang" 1 --all
  rm -r "$app/.storybook" "$app/packages"
  for name in "${settings[@]}"; do
    rm -f "$app/$name"
  done
  mkdir -p "$app/src/config"
  for name in config/server src/config/app.config src/lib/setupTests; do
    mkdir -p "$app/${name%/*}"
    [ "$lang" != typescript ] || name="$name.ts"
    [ "$lang" = typescript ] || name="$name.js"
    doubling "$app/$name"
    expect_fail leaf "$app" "$lang" test --all
    grep -q "^bin/test: no mirrored test for $name " "${LAST_LOG}" || die "$lang test took the source $name for a settings file"
    rm "$app/$name"
  done
  rm -r "$app/config" "$app/src/config" "$app/src/lib"
  doubling "$app/src/app.config.$ext"
  no_twin_for "$app" "$lang" "src/app.config.$ext" "tests/app.config.test.$ext" --all
  rm "$app/src/app.config.$ext"
}

section_root_settings() {
  local lang="$1" app
  committed_app
  root_settings "$app" "$lang"
}

test_option_values() {
  say "Rust's and iOS's bin/test keep an option's value that names a path"
  local stubs="$WORK/value-tools" app="$WORK/value-app"
  mkdir -p "$stubs" "$app/core" "$app/scratch"
  : >"$app/core/Cargo.toml"
  : >"$app/Package.swift"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "TOOL args=[$*]"' >"$stubs/cargo"
  cp "$stubs/cargo" "$stubs/swift"
  chmod +x "$stubs/cargo" "$stubs/swift"
  run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_rust/test" \
    -p core --manifest-path core/Cargo.toml core
  grep -qxF "TOOL args=[llvm-cov --workspace --fail-under-lines 100 -p core --manifest-path core/Cargo.toml]" \
    "${LAST_LOG}" || die "Rust bin/test dropped an option's value that names a path, or kept a named path"
  run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_ios/test" \
    --scratch-path scratch --build-path scratch scratch
  grep -qF "TOOL args=[test --disable-automatic-resolution --enable-code-coverage -Xswiftc -warnings-as-errors -Xcc -Werror --scratch-path scratch --build-path scratch]" \
    "${LAST_LOG}" || die "iOS bin/test dropped an option's value that names a path, or kept a named path"
  return 0
}

svelte_apps() {
  local dir spec want
  dir="$(mktemp -d "$WORK/app.XXXXXX")"
  for spec in 'svelte { "dependencies": { "svelte": "5" } }' 'svelte { "devDependencies": { "svelte": "5" } }' \
    'svelte { "peerDependencies": { "svelte": "5" } }' 'javascript { "devDependencies": { "svelte-check": "4" } }' \
    'javascript { "name": "svelte" }' 'javascript { "dependencies":'; do
    want="${spec%% *}"
    printf '%s\n' "${spec#* }" >"$dir/package.json"
    assert_eq "$(app_language "$dir")" "$want" "the language of an app whose package.json is ${spec#* }"
  done
  printf '{ "devDependencies": { "svelte": "5" } }\n' >"$dir/package.json"
  : >"$dir/tsconfig.json"
  assert_eq "$(app_language "$dir")" svelte "the language of a Svelte app with a tsconfig.json"
}

language_sections typescript root_settings
run_tests test_app_language test_option_values test_settings_root test_settings_root_ci test_cargo_workspace
