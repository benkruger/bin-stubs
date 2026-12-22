#!/usr/bin/env bash

section_ci_plants() {
  local lang="$1" app spec warning
  committed_app
  case "$lang" in
    typescript | javascript | svelte)
      spec="$app/tests/add.test.ts"
      [ "$lang" != javascript ] || spec="$app/tests/index.test.js"
      [ "$lang" != svelte ] || spec="$app/tests/Add.test.js"
      cp "$spec" "$WORK/spec.keep"
      printf '%s\n' '' 'test("warns", () => {' \
        '  Reflect.get(globalThis, "process").emitWarning("old", "DeprecationWarning");' '});' >>"$spec"
      NODE_OPTIONS=--no-deprecation expect_fail leaf "$app" "$lang" ci --force
      grep -q "step 'test' printed a warning" "${LAST_LOG}" || die "$lang passed a step that printed a warning"
      mv "$WORK/spec.keep" "$spec"
      cp "$app/package.json" "$WORK/package.warn"
      for warning in "npm warn planted" "Warning: planted"; do
        (cd "$app" && npm pkg set "scripts.build=echo $warning")
        expect_fail leaf "$app" "$lang" ci --force
        grep -q "step 'build' printed a warning" "${LAST_LOG}" || die "$lang passed a build that printed: $warning"
      done
      mv "$WORK/package.warn" "$app/package.json"
      ;;
    rust)
      mv "$app/rust-toolchain.toml" "$WORK/toolchain.keep"
      printf '[toolchain]\ncomponents = ["llvm-tools-preview"]\n' >"$app/rust-toolchain.toml"
      CI="" expect_fail leaf "$app" "$lang" ci --force
      grep -qF "toolchain: rust-toolchain.toml has no channel" "${LAST_LOG}" ||
        die "$lang ci ran on a toolchain file that pins no channel"
      tr '"' "'" <"$WORK/toolchain.keep" >"$app/rust-toolchain.toml"
      CI="" expect_ok leaf "$app" "$lang" ci --force
      mv "$WORK/toolchain.keep" "$app/rust-toolchain.toml"
      ;;
    rails)
      cp "$app/.rubocop.yml" "$WORK/rubocop.keep"
      grep -v NewCops "$WORK/rubocop.keep" >"$app/.rubocop.yml"
      printf '%s\n' '# frozen_string_literal: true' '' 'class Included' '  include Comparable' '  def self.all' '    1' \
        '  end' 'end' >"$app/app/models/included.rb"
      expect_fail leaf "$app" "$lang" ci --force
      [ "$(grep -c "Layout/EmptyLinesAfterModuleInclusion" "${LAST_LOG}")" -eq 1 ] ||
        die "$lang ci reported a Layout offense other than once"
      rm "$app/app/models/included.rb"
      mv "$WORK/rubocop.keep" "$app/.rubocop.yml"
      cp "$app/Gemfile" "$WORK/gemfile.keep"
      echo "gem 'bin-stubs-absent', '0.0.1'" >>"$app/Gemfile"
      expect_fail leaf "$app" "$lang" ci --force
      grep -q "packages: gems are missing or Gemfile.lock does not match the Gemfile; run bin/dependencies" "${LAST_LOG}" ||
        die "$lang ran without a gem its Gemfile names"
      mv "$WORK/gemfile.keep" "$app/Gemfile"
      ;;
  esac
}
