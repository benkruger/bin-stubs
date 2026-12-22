#!/usr/bin/env bash

section_format_plants() {
  local lang="$1" repo app
  committed_app
  case "$lang" in
    typescript | svelte)
      ln -s package.json "$app/link.json"
      expect_ok leaf "$app" "$lang" format --check --all
      expect_ok leaf "$app" "$lang" format --all
      rm "$app/link.json"
      ;;
    javascript)
      printf '%s\n' 'export const broken = (;' >"$app/src/broken.js"
      expect_fail leaf "$app" "$lang" format src/broken.js
      grep -q "src/broken.js" "${LAST_LOG}" || die "$lang format passed a file Biome cannot parse"
      rm "$app/src/broken.js"
      printf 'export const loose = {a:1}\n' >"$app/src/loose.js"
      expect_ok leaf "$app" "$lang" lint src/loose.js
      expect_fail leaf "$app" "$lang" format --check src/loose.js
      rm "$app/src/loose.js"
      printf '%s\n' 'import { b } from "./b.js";' 'import { a } from "./a.js";' '' 'export const both = a + b;' \
        >"$app/src/order.js"
      cp "$app/src/order.js" "$WORK/order.keep"
      expect_fail leaf "$app" "$lang" format --check src/order.js
      cmp -s "$WORK/order.keep" "$app/src/order.js" || die "$lang format --check rewrote a file"
      expect_ok leaf "$app" "$lang" format src/order.js
      expect_ok leaf "$app" "$lang" format --check src/order.js
      rm "$app/src/order.js"
      ;;
    ios)
      mkdir -p "$app/App"
      printf 'let  spaced=1\n' >"$app/App/Spaced.swift"
      git -C "$app" add App
      git -C "$app" commit -q -m "committed swift plant"
      expect_ok leaf "$app" "$lang" format --check
      expect_fail leaf "$app" "$lang" format --check App/Spaced.swift
      grep -q "App/Spaced.swift is not formatted" "${LAST_LOG}" || die "$lang format --check skipped a path it was given"
      git -C "$app" rm -rqf App
      git -C "$app" commit -q -m "committed swift plant gone"
      mkdir -p "$app/App"
      printf 'let  spaced=1\n' >"$app/App/Spaced.swift"
      expect_fail leaf "$app" "$lang" format --check --all
      grep -q "App/Spaced.swift is not formatted" "${LAST_LOG}" || die "$lang format --check skipped a file outside Sources"
      expect_ok leaf "$app" "$lang" format --all
      [ "$(cat "$app/App/Spaced.swift")" = "let spaced = 1" ] || die "$lang format skipped a file outside Sources"
      rm -r "$app/App"
      printf '{ "version": 1, "indentation": { "spaces": 8 } }\n' >"$repo/.swift-format"
      expect_fail leaf "$app" "$lang" format --check --all
      grep -qF "bin/format: Tests/AppTests/AddTests.swift is not formatted" "${LAST_LOG}" ||
        die "ios format --check ignored the repo's .swift-format"
      mv "$repo/.swift-format" "$app/Tests/.swift-format"
      expect_fail leaf "$app" "$lang" format --check --all
      grep -qF "bin/format: Tests/AppTests/AddTests.swift is not formatted" "${LAST_LOG}" ||
        die "ios format --check ignored a .swift-format inside the app"
      mkdir -p "$app/config"
      mv "$app/Tests/.swift-format" "$app/config/tests.swift-format"
      ln -s ../config/tests.swift-format "$app/Tests/.swift-format"
      expect_ok leaf "$app" "$lang" format --all
      expect_ok leaf "$app" "$lang" format --check --all
      rm -r "$app/Tests/.swift-format" "$app/config"
      expect_ok leaf "$app" "$lang" format --all
      printf 'public func broken( {\n' >"$app/Sources/App/Broken.swift"
      expect_fail leaf "$app" "$lang" format --check --all
      grep -qF "bin/format: Sources/App/Broken.swift is not formatted" "${LAST_LOG}" ||
        die "ios format --check passed a file swift-format cannot parse"
      rm "$app/Sources/App/Broken.swift"
      ;;
    python)
      notebook "$app"
      expect_fail leaf "$app" "$lang" format --check notes.ipynb
      grep -q "notes.ipynb" "${LAST_LOG}" || die "$lang format skipped a notebook"
      rm "$app/notes.ipynb"
      ;;
    rust)
      expect_ok leaf "$app" "$lang" format src/lib.rs Cargo.toml
      expect_ok leaf "$app" "$lang" format --check src/lib.rs
      ;;
    rails)
      cp "$app/.rubocop.yml" "$WORK/rubocop.keep"
      grep -v NewCops "$WORK/rubocop.keep" >"$app/.rubocop.yml"
      printf '%s\n' '# frozen_string_literal: true' '' 'class Included' '  include Comparable' '  def self.all' '    1' \
        '  end' 'end' >"$app/app/models/included.rb"
      expect_fail leaf "$app" "$lang" format --check app/models/included.rb
      grep -q "Layout/EmptyLinesAfterModuleInclusion" "${LAST_LOG}" || die "$lang format --check let a pending cop stay off"
      expect_ok leaf "$app" "$lang" format app/models/included.rb
      [ -z "$(sed -n 5p "$app/app/models/included.rb")" ] || die "$lang format left a pending cop's offense"
      rm "$app/app/models/included.rb"
      printf 'inherit_from: missing.yml\n' >"$app/.rubocop.yml"
      expect_fail leaf "$app" "$lang" format app/models/add.rb
      grep -q "missing.yml" "${LAST_LOG}" || die "$lang format passed a RuboCop that could not run"
      mv "$WORK/rubocop.keep" "$app/.rubocop.yml"
      ;;
  esac
}
