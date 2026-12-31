#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

checks_row() { row_of checks "$(summary)"; }

test_whole_repo() {
  say "the checks app runs again after any edit in the repo, and with --changed reads the changed files of every app"
  local repo path revisit
  repo="$(work_repo)"
  keep "$repo"
  copy_listed "$repo" '^(bin|checks/bin)/'
  printf 'checks\n' >"$repo/.apps"
  shell_app "$repo/tool"
  saying "$repo/checks/bin/guards" 'echo "guards ran"'
  saying "$repo/checks/test/harness/run" "echo \"asked: \$*\" >\"$WORK/asked\""
  mkdir -p "$repo/.claude/rules"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m repo
  expect_ok "$repo/bin/ci"
  assert_eq "$(checks_row)" PASS "the first run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(checks_row)" SKIP "a run with nothing changed"
  for path in README.md .claude/rules/one.md tool/notes.txt; do
    printf '# One\n' >"$repo/$path"
    expect_ok "$repo/bin/ci"
    assert_eq "$(checks_row)" PASS "a run after a new $path"
  done
  revisit="$(date -v+9d +%F 2>/dev/null || date -d '+9 days' +%F)"
  saying "$repo/checks/held" "revisit=$revisit" "[[ \"\$(date +%F)\" < \"\$revisit\" ]]"
  expect_ok "$repo/bin/ci"
  expect_ok "$repo/bin/ci"
  assert_eq "$(checks_row)" SKIP "a run before a pin's revisit date"
  answering "$WORK/later" date +%F "echo 9999-01-01"
  PATH="$WORK/later:$PATH" expect_fail "$repo/bin/ci"
  assert_eq "$(checks_row)" FAIL "a run after a pin's revisit date, with nothing edited"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m files
  printf 'more\n' | tee -a "$repo/README.md" >>"$repo/tool/notes.txt"
  expect_ok "$repo/checks/bin/ci" --changed --test
  assert_eq "$(cat "$WORK/asked")" "asked: --changed README.md tool/notes.txt" "the files a changed run's tests are given"
  printf '%s\n' '#!/usr/bin/env bash' "echo \$1" >"$repo/tool/loose"
  expect_fail "$repo/checks/bin/ci" --changed
  grep -q "^In tool/loose line 2:" "${LAST_LOG}" || die "the checks app missed a changed script inside an app"
}

test_one_language() {
  say "a repo given one language's files passes bin/ci and holds no other language's"
  local repo other
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  for other in "$repo"/*/bin/; do
    [[ "${other#"$repo"/}" =~ ^(checks|shell)/bin/$ ]] || die "a shell repo holds ${other#"$repo"/}"
  done
  lang=shell seed_of "$repo/tool"
  assert_eq "$(cut -s -f 3 "$repo/checks/copy-list" | LC_ALL=C sort -u | tr '\n' ' ')" "every shell " "who the list's files are for"
  [ -f "$repo/.claude/rules/shell-standards.md" ] || die "a shell repo got no shell rule"
  [ ! -e "$repo/.claude/rules/python-standards.md" ] || die "a shell repo got a Python rule"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/ci" --format --fix
  expect_ok "$repo/bin/ci"
  assert_eq "$(checks_row) $(row_of tool "$(summary)")" "PASS PASS" "bin/ci in a repo that holds only shell's files"
}

test_fresh_repo() {
  say "bin-stubs's files in a fresh repo"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo"
  assert_eq "$(sed 1d "$repo/checks/copy-list")" "$("$BIN_STUBS/bin/copy-list" | sed 1d)" "the list a fresh repo holds"
  in_run "$WORK/fresh-tmp" expect_ok "$repo/bin/ci"
  assert_eq "$(checks_row)" PASS "the guards through bin/ci"
  [ -z "$(left_in "$WORK/fresh-tmp")" ] || die "a fresh repo's bin/ci left temp files: $(left_in "$WORK/fresh-tmp")"

  local cfg="$repo/cfg" cov="$repo/coverage-config"
  mkdir -p "$cov/ok/test"
  plant_ok_configs "$cfg/ok"
  printf "require 'simplecov'\nSimpleCov.start do\n  enable_coverage :branch\n  minimum_coverage line: 100, branch: 100\nend\n" >"$cov/ok/test/test_helper.rb"
  printf '{ "defaultOptions": { "codeCoverage": true } }\n' >"$cov/ok/App.xctestplan"
  printf '# Probe\n\nA probe rule.\n' >"$repo/.claude/rules/probe.md"
  expect_ok "$BIN_STUBS/local/commands/stamp-rules" "$repo/.claude/rules/probe.md"
  expect_ok "$repo/bin/ci"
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
  expect_ok env PATH="$counter:$PATH" "$repo/checks/bin/guards"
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

run_tests test_whole_repo test_fresh_repo test_one_language
