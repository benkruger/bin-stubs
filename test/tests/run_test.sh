#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load seeds

test_one_language() {
  say "a repo given one language's files passes bin/ci and holds no other language's"
  local repo other
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  mkdir -p "$repo/tool"
  seed_shell "$repo/tool"
  for other in "$repo"/bin/_*/; do
    assert_eq "${other#"$repo"/}" "bin/_shell/" "the language folders a shell repo holds"
  done
  assert_eq "$(cut -s -f 3 "$repo/tests/copy-list" | LC_ALL=C sort -u | tr '\n' ' ')" "every shell " "who the list's files are for"
  [ -f "$repo/.claude/rules/shell-standards.md" ] || die "a shell repo got no shell rule"
  [ ! -e "$repo/.claude/rules/python-standards.md" ] || die "a shell repo got a Python rule"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)") $(row_of tool "$(summary)")" "PASS PASS" "bin/ci in a repo that holds only shell's files"
  expect_ok "$repo/tests/run"
}

test_fresh_repo() {
  say "bin-stubs's files in a fresh repo"
  local repo own
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo"
  for own in "$repo"/.claude/rules/bin-stubs-* "$repo/bin/copy-list" "$repo/bin/survey" "$repo/test" "$repo/checks" \
    "$repo/README.md" "$repo/.claude/skills/prime"; do
    [ ! -e "$own" ] || die "a fresh repo got a file only bin-stubs keeps: ${own#"$repo"/}"
  done
  assert_eq "$(sed 1d "$repo/tests/copy-list")" "$("$BIN_STUBS/bin/copy-list" | sed 1d)" "the list a fresh repo holds"

  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the guard suite through bin/ci"
  in_run "$WORK/fresh-tmp" expect_ok "$repo/tests/run"
  [ -z "$(left_in "$WORK/fresh-tmp")" ] || die "a fresh repo's tests/run left temp files: $(left_in "$WORK/fresh-tmp")"

  local cfg="$repo/cfg" cov="$repo/coverage-config"
  mkdir -p "$cov/ok/test"
  plant_ok_configs "$cfg/ok"
  printf "require 'simplecov'\nSimpleCov.start do\n  enable_coverage :branch\n  minimum_coverage line: 100, branch: 100\nend\n" >"$cov/ok/test/test_helper.rb"
  printf '{ "defaultOptions": { "codeCoverage": true } }\n' >"$cov/ok/App.xctestplan"
  printf '# Probe\n\nA probe rule.\n' >"$repo/.claude/rules/probe.md"
  expect_ok "$repo/bin/stamp-rules" "$repo/.claude/rules/probe.md"
  expect_ok "$repo/tests/run"
  local counter="$WORK/simplecov-counter" real_grep
  real_grep="$(command -v grep)"
  mkdir -p "$counter"
  cat >"$counter/grep" <<EOF
#!/usr/bin/env bash
case " \$* " in
  *"SimpleCov\\.start"*) printf 'scan\n' >>"$counter/log" ;;
esac
exec "$real_grep" "\$@"
EOF
  chmod +x "$counter/grep"
  printf 'VALUE = 1\n' >"$cov/ok/test/value.rb"
  expect_ok env PATH="$counter:$PATH" "$repo/tests/guards"
  assert_eq "$(wc -l <"$counter/log" | tr -d ' ')" 1 "the greps that looked for SimpleCov across three Ruby files"
}

plant_ok_configs() {
  local cfg="$1"
  mkdir -p "$cfg/.cargo" "$cfg/table" "$cfg/cfgs"
  printf '[package]\nname = "app"\n\n[lints.clippy.pedantic]\nlevel = "deny"\npriority = -1\n\n[lints.rust.unexpected_cfgs]\nlevel = "warn"\ncheck-cfg = [%s]\n' \
    "'cfg(coverage_nightly)'" >"$cfg/table/Cargo.toml"
  printf '[package]\nname = "app"\n\n[lints.rust.unexpected_cfgs]\nlevel = "deny"\npriority = -1\ncheck-cfg = ["cfg(tokio_unstable)"]\n' \
    >"$cfg/cfgs/Cargo.toml"
  printf '{ "%sschema": "x", "files": { "maxSize": 2000000 }, "formatter": { "indentStyle": "space" }, "assist": { "actions": { "source": { "organizeImports": "on" } } }, "linter": { "enabled": true, "rules": { "preset": "all", "style": "error" } } }\n' "\$" >"$cfg/biome.json"
  printf '%s\n' 'import base from "@eslint/js";' 'import svelte from "eslint-plugin-svelte";' '' \
    'export default [{ files: ["**/*.ts"], extends: [base, svelte.configs.recommended], rules: {' \
    '  "no-console": "error", eqeqeq: "error", "@typescript-eslint/no-explicit-any": 2, "svelte/no-at-html-tags": "error",' '} }];' \
    >"$cfg/eslint.config.js"
  printf 'plugins:\n  - rubocop-rails\nAllCops:\n  NewCops: enable\n  SuggestExtensions: false\nStyle/Documentation:\n  Enabled: false\nStyle/Copyright:\n  Enabled: true\n' >"$cfg/.rubocop.yml"
  printf 'max_width = 100\n' >"$cfg/rustfmt.toml"
  printf '[build]\nrustflags = ["-C", "target-cpu=native"]\n' >"$cfg/.cargo/config.toml"
  printf '#[derive(Debug)]\npub struct Probe;\n\n#[must_use]\npub fn probe() -> u8 {\n    1\n}\n' >"$cfg/probe.rs"
  printf '[package]\nname = "app"\n\n[lints.clippy]\npedantic = { level = "deny", priority = -1 }\n' >"$cfg/Cargo.toml"
  printf '[project]\nname = "app"\n\n[tool.ruff]\nline-length = 100\n\n[tool.ruff.format]\nquote-style = "double"\n\n[tool.ruff.lint]\nextend-select = ["ALL"]\n\n[tool.mypy]\npython_version = "3.12"\nplugins = ["pydantic.mypy"]\n' >"$cfg/pyproject.toml"
  printf '{ "lineLength": 100, "rules": { "AlwaysUseLowerCamelCase": true } }\n' >"$cfg/.swift-format"
  printf 'source-path=SCRIPTDIR\n' >"$cfg/.shellcheckrc"
}

run_tests test_fresh_repo test_one_language
