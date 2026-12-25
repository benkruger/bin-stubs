#!/usr/bin/env bash

hash_at() {
  (cd "$1/$2" && SHOW="${3:-}" "$1/bin/_$2/hashprobe")
}

same_hash() {
  local lang="$1" one="$2" two="$3" hash
  hash="$(hash_at "$one" "$lang")"
  [ "$(hash_at "$one" "$lang")" = "$hash" ] || die "a $lang app's hash changed with nothing changed"
  [ "$(hash_at "$two" "$lang")" = "$hash" ] || die "a $lang app's hash is another one at $two:
$(diff <(hash_at "$one" "$lang" 1) <(hash_at "$two" "$lang" 1))"
}

test_hash_places() {
  say "an app's hash is the same in every worktree and copy of its repo, whatever folder holds it"
  local repo lang name copy="$WORK/deep/er/copy" tree
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\$0\")/../lib/tree-sentinel.sh\"" \
    "if [ -n \"\${SHOW:-}\" ]; then tree_fingerprint; else tree_hash; fi" >"$WORK/probe"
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
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "apps"
  cp -R "$repo" "$copy"
  tree="$repo/.worktrees/one"
  git -C "$repo" worktree add -q "$tree"
  for lang in typescript svelte javascript python rails rust ios shell; do
    [ "$lang" != ios ] || mac_only test_hash_places || continue
    cp -R "$repo/$lang/node_modules" "$tree/$lang/"
    for name in "$tree" "$copy"; do
      same_hash "$lang" "$repo" "$name"
    done
  done
}
