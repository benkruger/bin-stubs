#!/usr/bin/env bash

hashes_at() {
  local repo="$1" into="$2" lang
  mkdir -p "$into"
  for lang in "${PLACED[@]}"; do
    (cd "$repo/$lang" && "$repo/bin/_$lang/hashprobe" >"$into/$lang") &
  done
  (cd "$repo" && ROOT_APP=1 bin/_shell/hashprobe >"$into/root") &
  wait
}

same_hashes() {
  local one="$1" two="$2" when="$3" name
  for name in "${PLACED[@]}" root; do
    grep -q '^app ' "$one/$name" || die "a $name app has no fingerprint $when"
    diff "$one/$name" "$two/$name" >"$WORK/places.diff" || die "a $name app's fingerprint is another one $when:
$(cat "$WORK/places.diff")"
  done
}

deep_reads() {
  local repo="$1" up lang
  for lang in typescript svelte javascript; do
    for up in ../../../../shared ../../../two/shared; do
      printf 'import "%s/one.js";\nexport const at = new URL("%s/one.js", import.meta.url);\n' "$up" "$up" >>"$repo/$lang/src/reads.js"
      printf '@import "%s/one.css";\n@source "%s";\n' "$up" "$up" >>"$repo/$lang/src/reads.css"
    done
    printf '{ "scripts": { "test": "node --env-file=../late.env --env-file=../../../shared/one.js --test" } }\n' >"$repo/$lang/package.json"
    printf '{ "extends": ["../shared/tsconfig.json", "../../../shared/deep.json"] }\n' >"$repo/$lang/tsconfig.json"
  done
  printf '{ "extends": ["../shared/biome.json", "../../../shared/deep.json"] }\n' >"$repo/javascript/biome.json"
  printf 'extend = "../../../../shared/deep.toml"\n' >"$repo/python/src/ruff.toml"
  printf 'gem "deep", path: "../../../shared/deep"\n' >"$repo/rails/Gemfile"
  printf '%s\n' 'PATH' '  remote: ../../../shared/deep' '  specs:' '    deep (0.1.0)' '' 'PLATFORMS' '  ruby' '' 'DEPENDENCIES' \
    '  deep!' >"$repo/rails/Gemfile.lock"
  printf 'pub const DEEP: &str = include_str!("../../../../shared/one.js");\n' >>"$repo/rust/src/lib.rs"
  printf 'deep = { path = "../../../shared/deep" }\n' >>"$repo/rust/Cargo.toml"
  printf '#include "../../../shared/deep.xcconfig"\n' >"$repo/ios/App.xcconfig"
  printf 'let package = Package(name: "App", dependencies: [.package(path: "../../../shared/deep")])\n' >"$repo/ios/Package.swift"
  printf '%s\n' ". \"\$(dirname \"\$0\")/../../../shared/deep.sh\"" "cat \"\$(dirname \"\$0\")/../../../shared/one.js\"" \
    "cat \"\$(dirname \"\$0\")/../../../.env\"" >>"$repo/shell/tool"
  mkdir -p "$repo/shared/deep/src"
  printf '[package]\nname = "deep"\n' >"$repo/shared/deep/Cargo.toml"
  printf 'pub fn one() {}\n' >"$repo/shared/deep/src/lib.rs"
  printf 'let package = Package(name: "Deep")\n' >"$repo/shared/deep/Package.swift"
  printf '{}\n' >"$repo/shared/deep.json"
  printf 'p { top: 0 }\n' >"$repo/shared/one.css"
  printf 'line-length = 100\n' >"$repo/shared/deep.toml"
  printf 'ONE = 1\n' >"$repo/shared/deep.xcconfig"
  printf 'one=1\n' | tee "$repo/shared/deep.sh" "$repo/.env" >/dev/null
}

test_hash_places() {
  say "an app's hash is the same in every worktree and copy of its repo, whatever folder holds it"
  local repo lang name copy="$WORK/deep/er/copy" tree
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\$0\")/../lib/tree-sentinel.sh\"" \
    tree_fingerprint >"$WORK/probe"
  chmod +x "$WORK/probe"
  mkdir -p "$repo/shared" "$WORK/beside/src" "$WORK/deep/er"
  for lang in typescript svelte javascript python rails rust ios shell; do
    cp "$WORK/probe" "$repo/bin/_$lang/hashprobe"
    mkdir -p "$repo/$lang/src" "$repo/$lang/node_modules/.bin"
    printf 'one\n' >"$repo/$lang/src/one.txt"
    printf '%s\n' '#!/usr/bin/env bash' >"$repo/$lang/node_modules/.bin/tsc"
    chmod +x "$repo/$lang/node_modules/.bin/tsc"
  done
  for name in .editorconfig .rubocop.yml ruff.toml .shellcheckrc .swift-format; do
    printf '\n' >"$WORK/$name"
  done
  for lang in typescript svelte javascript; do
    printf '{ "scripts": { "test": "node --env-file=../late.env --test" } }\n' >"$repo/$lang/package.json"
    printf 'import "../../shared/one.js";\nimport "../../shared/late.js";\n' >"$repo/$lang/src/reads.js"
    printf '{ "extends": "../shared/tsconfig.json" }\n' >"$repo/$lang/tsconfig.json"
  done
  printf '{}\n' | tee "$repo/shared/tsconfig.json" "$repo/shared/biome.json" "$repo/shared/nyc.json" >/dev/null
  printf '{ "extends": ["../shared/biome.json"] }\n' >"$repo/javascript/biome.json"
  printf '{ "extends": ["./shared/biome.json"] }\n' >"$repo/biome.json"
  printf '{ "extends": "./shared/nyc.json" }\n' >"$repo/.c8rc"
  printf 'export const one = 1;\n' >"$repo/shared/one.js"
  printf '[tool.ruff]\nextend = "../shared/late.toml"\n' >"$repo/python/pyproject.toml"
  printf '[package]\nname = "beside"\n' >"$WORK/beside/Cargo.toml"
  printf 'pub fn one() {}\n' >"$WORK/beside/src/lib.rs"
  printf '[package]\nname = "app"\n\n[dependencies]\nbeside = { path = "%s" }\n' "$WORK/beside" >"$repo/rust/Cargo.toml"
  printf 'pub const ONE: &str = include_str!("../../shared/one.js");\n' >"$repo/rust/src/lib.rs"
  mkdir -p "$repo/ios/App.xcodeproj"
  printf '%s\n' '{ objects = {' 'A = {isa = PBXFileReference; path = ../shared/one.js; sourceTree = SOURCE_ROOT; };' \
    'B = {isa = PBXFileReference; path = ../shared/late.swift; sourceTree = SOURCE_ROOT; }; }; }' \
    >"$repo/ios/App.xcodeproj/project.pbxproj"
  printf '%s\n' '#!/usr/bin/env bash' "cat \"\$(dirname \"\$0\")/../shared/one.js\"" >"$repo/shell/tool"
  deep_reads "$repo"
  cp -R "$SHIPPED/test" "$repo/test"
  printf 'one\n' | tee "$repo/.editorconfig" "$repo/.rubocop.yml" "$repo/ruff.toml" "$repo/.shellcheckrc" "$repo/.swift-format" \
    "$repo/rustfmt.toml" >/dev/null
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "apps"
  git init -q -b main "$WORK/deep"
  mkdir -p "$WORK/deep/shared"
  cp -R "$repo" "$copy"
  cp -R "$repo/shared/." "$WORK/deep/shared/"
  tree="$repo/.worktrees/one"
  git -C "$repo" worktree add -q "$tree"
  git -C "$repo" worktree add -q "$repo/.worktrees/two"
  PLACED=(typescript svelte javascript python rails rust shell)
  if mac_only test_hash_places; then
    PLACED+=(ios)
  fi
  for lang in "${PLACED[@]}"; do
    cp -R "$repo/$lang/node_modules" "$tree/$lang/"
  done
  hashes_at "$repo" "$WORK/at/repo"
  hashes_at "$repo" "$WORK/at/again"
  hashes_at "$tree" "$WORK/at/tree"
  hashes_at "$copy" "$WORK/at/copy"
  same_hashes "$WORK/at/repo" "$WORK/at/again" "with nothing changed"
  same_hashes "$WORK/at/repo" "$WORK/at/tree" "in a worktree"
  same_hashes "$WORK/at/repo" "$WORK/at/copy" "in a copy another repo holds"

  printf 'two\n' | tee "$tree/.editorconfig" "$tree/.rubocop.yml" "$tree/ruff.toml" "$tree/.shellcheckrc" "$tree/.swift-format" \
    "$tree/rustfmt.toml" "$tree/shared/one.js" >/dev/null
  git -C "$tree" commit -q -am "two"
  hashes_at "$tree" "$WORK/at/branch"
  git -C "$repo" merge -q --squash one
  hashes_at "$repo" "$WORK/at/landed"
  same_hashes "$WORK/at/branch" "$WORK/at/landed" "once its branch landed"
}
