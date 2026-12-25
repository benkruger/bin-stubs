#!/usr/bin/env bash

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

plant_bad_configs() {
  local cfg="$1" repo="$2" dir mdtoken pytoken rbtoken
  for dir in files formatter assist variable shorthand member computed local package dynamic require config .cargo mypy \
    linked inline quoted levels plugin simplecov options overrides formatteroff linteroff linteropts allcops newcops \
    ruffkey rcpair rcdotless dotbiome rustdq rustsq plugdot plugquote; do
    mkdir -p "$cfg/$dir"
  done
  printf '[tool]\nmypy.plugins = ["loosen"]\n' >"$cfg/plugdot/pyproject.toml"
  printf '[tool."mypy"]\nplugins = [\n  "loosen",\n]\n' >"$cfg/plugquote/pyproject.toml"
  printf 'LOOSE = 1\n' | tee "$cfg/plugdot/loosen.py" >"$cfg/plugquote/loosen.py"
  printf '"disable_all_formatting" = true\n' >"$cfg/rustdq/rustfmt.toml"
  printf "'ignore' = [\"src/legacy.rs\"]\n" >"$cfg/rustsq/.rustfmt.toml"
  printf '{ "linter": { "enabled": false } }\n' >"$cfg/dotbiome/.biome.json"
  printf '{ "formatter": { "enabled": false } }\n' >"$cfg/dotbiome/.biome.jsonc"
  printf 'source-path=SCRIPTDIR disable=SC2086\n' >"$cfg/rcpair/.shellcheckrc"
  printf 'disable=SC2034\n' >"$cfg/rcdotless/shellcheckrc"
  ln -s ../assist/biome.json "$cfg/linked/biome.json"
  printf '[tool]\nruff = { lint = { ignore = ["F"] } }\nmypy = { ignore_errors = true }\n' >"$cfg/inline/pyproject.toml"
  printf '[tool."ruff".lint]\n%signore%s = ["F"]\n' "'" "'" >"$cfg/quoted/pyproject.toml"
  printf '[lints]\nrust = { unsafe_code = "forbid", dead_code = "%s" }\n' allow >"$cfg/levels/Cargo.toml"
  printf '[tool.mypy]\nplugins = ["loosen"]\n' >"$cfg/plugin/pyproject.toml"
  printf 'LOOSE = 1\n' >"$cfg/plugin/loosen.py"
  printf 'SimpleCov.start do\n  minimum_coverage line: 100, branch: 100\n  skip %%w[/app/]\nend\n' >"$cfg/simplecov/test_helper.rb"
  printf 'SimpleCov.start\n' >"$cfg/.simplecov"
  rbtoken='$'
  rbtoken+='VERBOSE = nil'
  printf '%s\n' "$rbtoken" >"$repo/hush.rb"
  rbtoken='Warning[:deprecated] '
  rbtoken+='= false'
  printf '%s\n' "$rbtoken" >>"$repo/hush.rb"
  rbtoken='$'
  printf '%s\n' "$rbtoken-v = nil" "$rbtoken-w = false" >>"$repo/hush.rb"
  mkdir -p "$repo/rbquiet/tools"
  sed -e "s/@V@/\$VERB""OSE/g" >"$repo/rbquiet/quiet.rb" <<'EOF'
@V@ &&= nil
@V@, unused = nil, 1
Warning.[]=(:deprecated, false)
@V@ = (nil)
Warning[:experimental] = !true
silence_warnings { load "x.rb" }
Warning.send(:[]=, :performance, false)
::Warning[:deprecated] ||= false
puts @V@ == true
p(@V@, 1)
@V@ = true
Warning.extend(Module.new)
Warning.ignore(:missing_ivar)
def Warning.warn(*)
end
module Warning
end
alias $quiet @V@
Warning.warn("visible")
level = Warning[:deprecated]
EOF
  printf '%s\n' 'type Query {' '  users(first: Int!): [User!]!' '}' >"$repo/rbquiet/api.schema"
  sed -e "s/@V@/\$VERB""OSE/g" >"$repo/rbquiet/Rakefile" <<'EOF'
task :quiet do
  @V@ &&= false
end
EOF
  printf '%s\n' '#!/usr/bin/env ruby' "Kernel::Warning[:deprecated] = !true" >"$repo/rbquiet/tools/quiet"
  printf 'def broken(\n' >"$repo/rbquiet/broken.rb"
  mkdir -p "$repo/skipmore/tests" "$repo/skipmore/test" "$repo/skipmore/ios/Tests"
  printf '%s\n' 'test.concurrent.skip("a", () => {});' 'test("b", { skip: "later" }, () => {});' >"$repo/skipmore/a.test.ts"
  printf '%s\n' 'import pytest' 'from pytest import mark' 'pytestmark = pytest.mark.skip' '' '' '@mark.xfail' 'def test_b():' \
    '    pass' '' '' 'collect_ignore = ["x.py"]' >"$repo/skipmore/tests/test_b.py"
  printf '%s\n' 'class BTest' '  def test_b' '    skip_until 2099, 1, 1, "later"' '  end' 'end' >"$repo/skipmore/test/b_test.rb"
  printf '%s\n' 'import Testing' '' '@Test(.enabled(if: false)) func b() {}' >"$repo/skipmore/ios/Tests/BTests.swift"
  printf '%s\n' 'import unittest' 'from unittest import skip' '' '' '@skip("later")' 'def test_c() -> None:' \
    '    raise unittest.SkipTest("later")' >"$repo/skipmore/tests/test_c.py"
  printf '%s\n' 'def pytest_ignore_collect(collection_path):' '    return "slow" in str(collection_path)' \
    >"$repo/skipmore/conftest.py"
  mkdir -p "$repo/skipmore/spec"
  printf '%s\n' 'xcontext "a" do' '  it "x", skip: true do' '  end' '  it "y", :focus do' '  end' 'end' \
    >"$repo/skipmore/spec/c_spec.rb"
  printf '%s\n' 'test("c", (c) => {' '  c.skip();' '});' >"$repo/skipmore/c.test.ts"
  printf 'echo %s1\n' '$' >"$repo/bin/plain.sh"
  printf 'x\n' >"$repo/sealed.txt"
  chmod 000 "$repo/sealed.txt"
  printf '{ "linter": { "enabled": true, "rules": { "preset": "all", "style": "warn" } } }\n' >"$cfg/biome.json"
  printf 'export default [{ rules: { "no-console": "error", eqeqeq: 0 } }];\n' >"$cfg/eslint.config.js"
  printf 'Style/StringLiterals:\n  EnforcedStyle: double_quotes\n' >"$cfg/.rubocop.yml"
  printf '[lints.clippy]\nall = "%s"\n' allow >"$cfg/Cargo.toml"
  printf '[tool.ruff.lint.per-file-ignores]\n"tests/*" = ["S101"]\n' >"$cfg/pyproject.toml"
  printf '{ "rules": { "AlwaysUseLowerCamelCase": false } }\n' >"$cfg/.swift-format"
  printf 'disable=SC2034\n' >"$cfg/.shellcheckrc"
  printf '{ "default": true }\n' >"$cfg/.markdownlint.json"
  printf '{}\n' >"$cfg/brakeman.ignore"
  printf 'src/\n' >"$cfg/.prettierignore"
  printf '{ "files": { "includes": ["**", "!src/legacy.js"] } }\n' >"$cfg/files/biome.json"
  printf '{ "formatter": { "includes": ["**", "!src/legacy.js"] } }\n' >"$cfg/formatter/biome.json"
  printf '{ "assist": { "enabled": false } }\n' >"$cfg/assist/biome.json"
  printf '{ "overrides": [{ "includes": ["src/**"], "linter": { "enabled": false } }] }\n' >"$cfg/overrides/biome.json"
  printf '{ "formatter": { "enabled": false } }\n' >"$cfg/formatteroff/biome.json"
  printf '{ "linter": { "enabled": false } }\n' >"$cfg/linteroff/biome.json"
  printf 'export default [{ linterOptions: { noInlineConfig: false } }];\n' >"$cfg/linteropts/eslint.config.js"
  printf 'AllCops:\n  Exclude:\n    - legacy/**/*\n' >"$cfg/allcops/.rubocop.yml"
  printf 'AllCops:\n  NewCops: disable\n' >"$cfg/newcops/.rubocop.yml"
  printf '[tool.ruff]\nexclude = ["legacy"]\n' >"$cfg/ruffkey/pyproject.toml"
  printf 'exclude = ["legacy"]\n' >"$cfg/ruff.toml"
  printf 'const strict = { "no-console": "error" };\n\nexport default [{ rules: strict }];\n' >"$cfg/variable/eslint.config.js"
  printf 'const rules = { "no-console": "error" };\n\nexport default [{ rules }];\n' >"$cfg/shorthand/eslint.config.js"
  printf 'const base = { rules: { "no-console": "error" } };\nbase.rules.eqeqeq = "error";\n\nexport default [base];\n' >"$cfg/member/eslint.config.js"
  printf 'export default [{ ["rules"]: { "no-console": "error" } }];\n' >"$cfg/computed/eslint.config.js"
  printf 'import base from "./base.js";\n\nexport default [base];\n' >"$cfg/local/eslint.config.js"
  printf 'import quiet from "eslint-config-prettier";\n\nexport default [quiet];\n' >"$cfg/package/eslint.config.js"
  printf 'const name = "x";\n\nexport default [(await import(name)).default];\n' >"$cfg/dynamic/eslint.config.js"
  printf 'export default [{ rules: { eqeqeq: ["error", "smart"] } }];\n' >"$cfg/options/eslint.config.js"
  printf 'require:\n  - ./loose.rb\n' >"$cfg/require/.rubocop.yml"
  printf -- '--except Style/StringLiterals\n' >"$cfg/.rubocop"
  printf -- '---\n:skip_checks:\n- CheckSQL\n' >"$cfg/config/brakeman.yml"
  printf 'too-many-arguments-threshold = 20\n' >"$cfg/clippy.toml"
  printf 'disable_all_formatting = true\n' >"$cfg/rustfmt.toml"
  printf '[build]\nrustflags = ["--cap-lints", "%s"]\n' allow >"$cfg/.cargo/config.toml"
  printf '%s\n' '#[cfg_attr(' '    all(),' '    allow(dead_code)' ')]' 'fn a() {}' '' '# [allow(dead_code)]' 'fn b() {}' '' \
    '#[rustfmt::skip]' 'fn c() {}' '' '#[cfg_attr(test, ignore)]' 'fn d() {}' '' '#[cfg(not(coverage))]' 'fn e() {}' '' \
    'fn f() -> bool {' '    cfg!(coverage)' '}' '' '#[cfg(not(coverage_nightly))]' 'fn g() {}' 'fn h() -> bool {' \
    '    cfg!(coverage_nightly)' '}' '#![cfg_attr(coverage_nightly, feature(coverage_attribute))]' \
    '#![cfg_attr(all(), allow(dead_code), feature(coverage_attribute))]' \
    '#![cfg_attr(coverage_nightly, coverage(off), feature(coverage_attribute))]' \
    '#[arg(long, value_parser = coverage_threshold)]' >"$cfg/quiet.rs"
  printf '[project]\nname = "app"\n\n[tool.mypy]\nignore_missing_imports = true\n' >"$cfg/mypy/pyproject.toml"
  printf '[mypy]\nstrict = False\n' >"$cfg/mypy.ini"
  printf '[mypy]\nignore_errors = True\n' >"$cfg/setup.cfg"
  mdtoken="markdownlint-"
  mdtoken+="configure-file"
  printf '# Configured\n\n<!-- %s {"MD018": false} -->\n' "$mdtoken" >"$repo/configured.md"
  pytoken="no_type_"
  pytoken+="check"
  printf 'from typing import %s\n' "$pytoken" >"$repo/unchecked.py"
}

check_bad_configs() {
  local msg
  for msg in "biome.json: Biome settings outside its list" \
    "eslint.config.js: sets an ESLint rule to anything but a bare error" \
    ".rubocop.yml: RuboCop settings outside its list" \
    "Cargo.toml:2: a lint level other than warn, deny or forbid" \
    "pyproject.toml: Ruff settings outside its list" \
    ".swift-format: turns a swift-format rule off" \
    ".shellcheckrc: holds a directive other than" \
    "rcpair/.shellcheckrc: holds a directive other than" \
    "rcdotless/shellcheckrc: holds a directive other than" \
    ".markdownlint.json: markdownlint runs with its default rules" \
    "brakeman.ignore: Brakeman ignores no warning" \
    ".prettierignore: Prettier formats every file, so it has no ignore file" \
    "files/biome.json: Biome settings outside its list" \
    "formatter/biome.json: Biome settings outside its list" \
    "assist/biome.json: Biome settings outside its list" \
    "overrides/biome.json: Biome settings outside its list" \
    "formatteroff/biome.json: Biome settings outside its list" \
    "linteroff/biome.json: Biome settings outside its list" \
    "dotbiome/.biome.json: Biome settings outside its list" \
    "dotbiome/.biome.jsonc: Biome settings outside its list" \
    "linteropts/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "allcops/.rubocop.yml: RuboCop settings outside its list" \
    "newcops/.rubocop.yml: RuboCop settings outside its list" \
    "ruffkey/pyproject.toml: Ruff settings outside its list" \
    "ruff.toml: Ruff settings outside its list" \
    "variable/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "shorthand/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "member/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "computed/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "local/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "package/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "dynamic/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "options/eslint.config.js: sets an ESLint rule to anything but a bare error" \
    "require/.rubocop.yml: RuboCop settings outside its list" \
    ".rubocop: RuboCop takes its options from bin/lint" \
    "config/brakeman.yml: Brakeman runs with bin/lint's options" \
    "clippy.toml: Clippy runs with its default settings" \
    "rustfmt.toml: turns rustfmt off" \
    "rustdq/rustfmt.toml: turns rustfmt off" \
    "rustsq/.rustfmt.toml: turns rustfmt off" \
    ".cargo/config.toml: sets a lint level in rustflags" \
    "quiet.rs:1: a Rust attribute or cfg! that" \
    "quiet.rs:7: a Rust attribute or cfg! that" \
    "quiet.rs:10: a Rust attribute or cfg! that" \
    "quiet.rs:13: a Rust attribute or cfg! that" \
    "quiet.rs:16: a Rust attribute or cfg! that" \
    "quiet.rs:20: a Rust attribute or cfg! that" \
    "quiet.rs:23: a Rust attribute or cfg! that" \
    "quiet.rs:26: a Rust attribute or cfg! that" \
    "quiet.rs:29: a Rust attribute or cfg! that" \
    "quiet.rs:30: a Rust attribute or cfg! that" \
    "mypy/pyproject.toml: mypy settings outside its list" \
    "mypy.ini: mypy takes its settings from [tool.mypy]" \
    "setup.cfg: mypy takes its settings from [tool.mypy]" \
    "linked/biome.json: Biome settings outside its list" \
    "inline/pyproject.toml: Ruff settings outside its list" \
    "inline/pyproject.toml: mypy settings outside its list" \
    "quoted/pyproject.toml: Ruff settings outside its list" \
    "levels/Cargo.toml:2: a lint level other than warn, deny or forbid" \
    "plugin/pyproject.toml: loads a mypy plugin from the app's own code" \
    "plugdot/pyproject.toml: loads a mypy plugin from the app's own code" \
    "plugquote/pyproject.toml: loads a mypy plugin from the app's own code" \
    "simplecov/test_helper.rb:3: leaves files out of coverage" \
    ".simplecov: SimpleCov starts in test/test_helper.rb"; do
    grep -qF "cfg/bad/$msg" "${LAST_LOG}" || die "lint configuration not checked: $msg"
  done
  grep -qF "cfg/bad/quiet.rs:28:" "${LAST_LOG}" && die "the coverage attribute's feature gate was flagged"
  grep -qF "cfg/bad/quiet.rs:31:" "${LAST_LOG}" && die "an attribute value named coverage_ was flagged"
  for msg in "configured.md:3" "unchecked.py:1" "hush.rb:1" "hush.rb:2" "hush.rb:3" "hush.rb:4"; do
    grep -qF "$msg: suppression comment" "${LAST_LOG}" || die "a suppression was not caught: $msg"
  done
  for msg in quiet.rb:1 quiet.rb:2 quiet.rb:3 quiet.rb:4 quiet.rb:5 quiet.rb:6 quiet.rb:7 quiet.rb:8 quiet.rb:12 \
    quiet.rb:13 quiet.rb:14 quiet.rb:16 quiet.rb:18 Rakefile:2 tools/quiet:2; do
    grep -qF "rbquiet/$msg: suppression comment" "${LAST_LOG}" || die "a Ruby warning-off was not caught: $msg"
  done
  for msg in quiet.rb:9 quiet.rb:10 quiet.rb:11 quiet.rb:19 quiet.rb:20 api.schema; do
    if grep -qF "rbquiet/$msg:" "${LAST_LOG}"; then
      die "Ruby code that keeps warnings on was flagged: $msg"
    fi
  done
  grep -qE "rbquiet/broken.rb:[0-9]+: Ruby [0-9.]+ \([^)]*\) cannot parse it" "${LAST_LOG}" || die "a Ruby file the guards cannot parse passed"
  for msg in a.test.ts:1 a.test.ts:2 tests/test_b.py:3 tests/test_b.py:6 tests/test_b.py:11 test/b_test.rb:3 \
    ios/Tests/BTests.swift:3 tests/test_c.py:5 tests/test_c.py:7 conftest.py:1 spec/c_spec.rb:1 spec/c_spec.rb:2 \
    spec/c_spec.rb:4 c.test.ts:2; do
    grep -qF "skipmore/$msg: a test that does not run" "${LAST_LOG}" || die "a test that does not run was not caught: $msg"
  done
  grep -qF "bin/plain.sh: entry point is not executable" "${LAST_LOG}" || die "a .sh file without a shebang escaped the script checks"
  grep -qF "a scan could not read every file" "${LAST_LOG}" || die "an unreadable file escaped the scans"
}

GUARD_COMMENT_PLANTS="data.json data.jsonc Gemfile Rakefile tasks.rake config.ru app.gemspec .gitattributes .shellcheckrc"

plant_guard_branches() {
  local repo="$1" name token
  local notes="$repo/more-comments" cfg="$repo/more-cfg" slow="$repo/more-limits" cov="$repo/more-coverage"
  mkdir -p "$notes" "$cfg/rusta/.cargo" "$cfg/rustallow/.cargo" "$slow/ini" "$slow/tox" "$slow/cfg" \
    "$repo/more-skips/tox" "$repo/more-skips/cfg" "$cov/spec" "$cov/Other.xcodeproj/xcshareddata/xcschemes"
  printf '%s\n' '{ "url": "http://x" }' '// flagged' | tee "$notes/data.json" >"$notes/data.jsonc"
  for name in Gemfile Rakefile tasks.rake config.ru app.gemspec; do
    printf '%s\n' "x = '#'" '# flagged' >"$notes/$name"
  done
  printf '%s\n' '# flagged' '* text=auto' >"$notes/.gitattributes"
  printf '%s\n' '# flagged' 'source-path=SCRIPTDIR' >"$notes/.shellcheckrc"
  printf '[build]\nrustflags = ["-A", "warnings"]\n' >"$cfg/rusta/.cargo/config.toml"
  printf '[build]\nrustflags = "--allow warnings"\n' >"$cfg/rustallow/.cargo/config.toml"
  printf '[mypy]\nstrict = False\n' >"$cfg/.mypy.ini"
  printf '%s\n' 'fn a() {}' '' '# [expect(dead_code)]' 'fn b() {}' >"$cfg/quiet.rs"
  token='#['
  token+='expect(dead_code)]'
  printf '%s\n' "$token" >"$cfg/hush.txt"
  printf '%s\n' 'export default {' '  hookTimeout: 60000,' '  teardownTimeout: 60000,' '};' >"$slow/jest.config.js"
  printf '%s\n' 'jest.setTimeout(60000);' 'setDefaultTimeout(60000);' >"$slow/c.test.ts"
  printf '%s\n' '{' '  "defaultOptions" : {' '    "testTimeoutsEnabled" : true,' \
    '    "maximumTestExecutionTimeAllowance" : 600' '  }' '}' >"$slow/Limits.xctestplan"
  printf '[pytest]\ntimeout = 60\n' | tee "$slow/ini/pytest.ini" >"$slow/tox/tox.ini"
  printf '[tool:pytest]\ntimeout = 60\n' >"$slow/cfg/setup.cfg"
  printf '[pytest]\npython_files = check_*.py\n' >"$repo/more-skips/tox/tox.ini"
  printf '[tool:pytest]\npython_classes = Check\n' >"$repo/more-skips/cfg/setup.cfg"
  printf '<TestAction codeCoverageEnabled = "NO">\n' >"$cov/Other.xcodeproj/xcshareddata/xcschemes/Other.xcscheme"
  printf '{ "defaultOptions": { "codeCoverage": { "targets": [] } } }\n' >"$cov/Targets.xctestplan"
  printf "require 'simplecov'\nSimpleCov.start do\n  minimum_coverage line: 100, branch: 100\n  filters.clear\nend\n" \
    >"$cov/spec/spec_helper.rb"
}

check_guard_branches() {
  local repo="$1" plant expected actual msg missed=""
  for plant in $GUARD_COMMENT_PLANTS; do
    expected="$(grep -n flagged "$repo/more-comments/$plant" | cut -d: -f1 | tr '\n' ' ')"
    actual="$(sed -nE "s|^guards: more-comments/$plant:([0-9]+): a comment.*|\1|p" "${LAST_LOG}" | tr '\n' ' ')"
    [ "$actual" = "$expected" ] || missed+=" [$plant comments: got $actual]"
  done
  for msg in "more-cfg/rusta/.cargo/config.toml: sets a lint level in rustflags" \
    "more-cfg/rustallow/.cargo/config.toml: sets a lint level in rustflags" \
    "more-cfg/.mypy.ini: mypy takes its settings from [tool.mypy]" \
    "more-cfg/quiet.rs:3: a Rust attribute or cfg! that" "more-cfg/hush.txt:1: suppression comment" \
    "more-limits/jest.config.js:2: raises the test time limit" "more-limits/jest.config.js:3: raises the test time limit" \
    "more-limits/c.test.ts:1: raises the test time limit" "more-limits/c.test.ts:2: raises the test time limit" \
    "more-limits/Limits.xctestplan:3: raises the test time limit" \
    "more-limits/Limits.xctestplan:4: raises the test time limit" \
    "more-limits/ini/pytest.ini:2: raises the test time limit" "more-limits/tox/tox.ini:2: raises the test time limit" \
    "more-limits/cfg/setup.cfg:2: raises the test time limit" \
    "more-skips/tox/tox.ini:2: leaves test files out of pytest's collection" \
    "more-skips/cfg/setup.cfg:2: leaves test files out of pytest's collection" \
    "more-coverage/Other.xcodeproj/xcshareddata/xcschemes/Other.xcscheme:1: turns code coverage off" \
    "more-coverage/Targets.xctestplan:1: turns code coverage off" \
    "more-coverage/spec/spec_helper.rb:4: leaves files out of coverage"; do
    grep -qF "guards: $msg" "${LAST_LOG}" || missed+=" [$msg]"
  done
  [ -z "$missed" ] || die "a guard branch passed its planted violation:$missed"
}

pin_names() {
  local app="$1"
  if [ -f "$app/package.json" ]; then
    jq -r '((.dependencies // {}), (.devDependencies // {}) | to_entries[] | select(.value != "latest") | .key),
      ((.overrides // {}) | keys[])' "$app/package.json"
  fi
  if [ -f "$app/pyproject.toml" ]; then
    grep -oE '"[A-Za-z0-9_.-]+(\[[^]]*\])?[^";]*(==|<|~=|!=|@)[^"]*"' "$app/pyproject.toml" |
      sed -E 's/^"([A-Za-z0-9_.-]+).*/\1/' || true
  fi
  if [ -f "$app/Gemfile" ]; then
    sed -nE "s/^[[:space:]]*gem ['\"]([^'\"]+)['\"], *['\"].*/\1/p" "$app/Gemfile"
  fi
}

pin_findings() {
  local checks="$1" app name
  shift
  for app in "$@"; do
    while IFS= read -r name; do
      [ -n "$name" ] || continue
      grep -qxF -- "pins=$name" "$checks"/* 2>/dev/null || echo "${app##*/} pins $name with no check in checks/ naming it"
    done < <(pin_names "$app" | sort -u)
  done
}

test_pins() {
  say "every pin a test app makes has a dated check"
  local lang found found_name want="" root
  root="$(cd "$HERE/.." && pwd)"
  for lang in typescript svelte javascript python rails; do
    "seed_$lang" "$WORK/pins/$lang"
  done
  found="$(pin_findings "$root/checks" "$WORK/pins"/*)"
  [ -z "$found" ] || die "$found"
  copy_dir "$root/checks" "$WORK/pin-checks"
  rm "$WORK/pin-checks/typescript-6.0"
  assert_eq "$(pin_findings "$WORK/pin-checks" "$WORK/pins/typescript")" \
    "typescript pins typescript with no check in checks/ naming it" "a pin whose own check is gone"
  jq '.overrides["left-pad"] = "1.0.0" | .devDependencies["@biomejs/biome"] = "^2.0.0" | .dependencies["is-odd"] = "1.0.0"
    | .dependencies.shadow = "1.0.0" | .devDependencies.shadow = "latest"
    | .dependencies.mirror = "latest" | .devDependencies.mirror = "1.0.0"' \
    "$WORK/pins/javascript/package.json" >"$WORK/pins.json"
  mv "$WORK/pins.json" "$WORK/pins/javascript/package.json"
  perl -pi -e 's/"ruff>=0.8"/"ruff==0.8"/; s/"mypy>=2.4"/"mypy~=2.4"/; s/"pytest>=8"/"pytest>=8,<9"/;
    s/"pytest-cov>=6"/"pytest-cov!=6.0", "pkg \@ https:\/\/example.com\/pkg.whl", "black[d]==24.0"/;
    s/(dev = \[)/$1"tomli>=1.1; python_version < \x273.11\x27", /' "$WORK/pins/python/pyproject.toml"
  printf '%s\n' "gem 'rack', '< 3'" 'gem "json", "2.0.0"' "  gem 'thor', '1.0.0'" >>"$WORK/pins/rails/Gemfile"
  found="$(pin_findings "$root/checks" "$WORK/pins"/*)"
  for found_name in "javascript @biomejs/biome" "javascript is-odd" "javascript left-pad" "javascript mirror" \
    "javascript shadow" \
    "python black" "python mypy" \
    "python pkg" "python pytest" "python pytest-cov" "python ruff" "rails json" "rails rack" "rails thor"; do
    want+="${found_name% *} pins ${found_name#* } with no check in checks/ naming it"$'\n'
  done
  assert_eq "$found" "${want%$'\n'}" "pins with no check"
}
