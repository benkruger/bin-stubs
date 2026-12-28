#!/usr/bin/env bash

plant_bad_rules() {
  local rules="$1/.claude/rules"
  {
    printf '# Wide\n\n'
    head -c 2100 /dev/zero | tr '\0' 'a'
    printf '\n'
  } >"$rules/wide.md"
  {
    printf '# Narrow\n\n'
    for _ in $(seq 1 16); do printf '%80s\n' '' | sed 's/ /✓/g'; done
  } >"$rules/narrow.md"
  {
    printf '# Wrap\n\n'
    printf '%s\n' "- A line whose last space sits before column eighty, then one long path: bin/_typescript/lib/some/very/long/path/name.sh"
  } >"$rules/wrap.md"
  printf '## Lead\n\n# Late\n' >"$rules/late.md"
  printf '# One\n\n# Two\n' >"$rules/twice.md"
  printf '# Old\n\nThis rule %s applied.\n' "formerly" >"$rules/old.md"
  printf '# Moved\n\nThis rule was %s flow.\n' "ported from" >"$rules/moved.md"
  printf '# Present\n\nIt takes the port from \x60PORT\x60, which is %s pick it.\n' "used to" >"$rules/present.md"
  printf -- '---\nname: front\n---\n\n# Front\n' >"$rules/front.md"
  printf -- '---\npaths:\n  - "src/**/*.ts"\n---\n\n# Scoped\n\nA rule for TypeScript files.\n' >"$rules/scoped.md"
  printf -- '---\npaths:\n  - "src/**/*.ts"\nname: mixed\n---\n\n# Mixed\n' >"$rules/mixed.md"
  {
    printf -- '---\npaths:\n  - "src/**/*.ts"\n  - "lib/**/*.ts"\n---\n# Roomy\n\n'
    for _ in $(seq 1 18); do printf -- '- A line.\n'; done
  } >"$rules/roomy.md"
  {
    printf -- '---\npaths:\n  - "src/**/*.ts"\n---\n# Full\n\n'
    for _ in $(seq 1 19); do printf -- '- A line.\n'; done
  } >"$rules/full.md"
  printf '# Story\n\n## %s\n\nText.\n' Why >"$rules/story.md"
  local heading n=0
  for heading in Rationale Background History Cross-references "How to apply" Cross-reference; do
    n=$((n + 1))
    printf '# Story\n\n## %s\n\nText.\n' "$heading" >"$rules/story$n.md"
  done
  mkdir -p "$rules/web" "$1/app/.claude/rules"
  printf '# Auth\n\nAuth.\n' >"$rules/web/auth.md"
  printf '# Nested\n\nThis rule %s applied.\n' "formerly" >"$1/app/.claude/rules/nested.md"
}

check_bad_rules() {
  local msg missed=""
  local narrative="narrative heading; an H2 is a constraint, a scope or ## The Rule"
  for msg in "wide.md: 2109 characters (cap 2000)" "wide.md:3: 2100 characters (cap 80)" "wrap.md:3: 120 characters (cap 80)" \
    'old.md:3: backward-facing wording ("formerly"); state what is true now' \
    'moved.md:3: backward-facing wording ("was ported from"); state what is true now' "full.md: 21 lines (cap 20)" \
    "front.md: frontmatter other than a paths: list, the only frontmatter a rule takes" \
    "mixed.md: frontmatter other than a paths: list, the only frontmatter a rule takes" "story.md: $narrative" \
    "story1.md: $narrative" "story2.md: $narrative" "story3.md: $narrative" \
    "story4.md: $narrative" "story5.md: $narrative" "story6.md: $narrative" \
    "web/auth.md: nested in a folder inside .claude/rules; move it up into .claude/rules"; do
    grep -qxF "guards: .claude/rules/$msg" "${LAST_LOG}" || missed+=" [$msg]"
  done
  for msg in ":3: backward-facing wording" ": no audit stamp"; do
    grep -qF "guards: app/.claude/rules/nested.md$msg" "${LAST_LOG}" || missed+=" [nested.md$msg]"
  done
  for msg in "late.md:1 .*MD041" "twice.md:3 .*MD025"; do
    grep -qE "^\.claude/rules/$msg" "${LAST_LOG}" || missed+=" [$msg]"
  done
  [ -z "$missed" ] || die "a rule's shape was not checked:$missed"
  ! grep -qE "narrow\.md(:[0-9]+)?: [0-9]+ (characters|lines)" "${LAST_LOG}" || die "a rule's cap counted bytes, not characters"
  ! grep -qF "app/.claude/rules/nested.md: nested in a folder" "${LAST_LOG}" ||
    die "a rule directly in an app's rules folder was failed as nested"
  ! grep -qF "present.md:3: backward-facing wording" "${LAST_LOG}" || die "present-tense wording was failed as backward-facing"
  ! grep -qE "scoped\.md(: frontmatter|:.*MD041)" "${LAST_LOG}" || die "a rule scoped by a paths: list was failed"
  ! grep -qE "roomy\.md: [0-9]+ lines" "${LAST_LOG}" || die "a rule's paths: list counted toward its line cap"
}

plant_bad_claude() {
  {
    printf 'Read .claude/rules/probe.md first; it %s differ.\n' "formerly"
    for _ in $(seq 1 401); do printf -- '- a line padded out to thirty-one\n'; done
  } >"$1/CLAUDE.md"
}

check_bad_claude() {
  local msg missed=""
  grep -qxF 'guards: CLAUDE.md:1: backward-facing wording ("formerly"); state what is true now' "${LAST_LOG}" ||
    missed+=" [backward-facing wording]"
  grep -qE '^CLAUDE\.md:1 .*MD041' "${LAST_LOG}" || missed+=" [no H1]"
  for msg in "402 lines (cap 400)" "13689 characters (cap 12000)" "points at the rules directory"; do
    grep -qxF "guards: CLAUDE.md: $msg" "${LAST_LOG}" || missed+=" [$msg]"
  done
  [ -z "$missed" ] || die "CLAUDE.md was not checked:$missed"
}

check_bad_settings() {
  local msg missed=""
  for msg in ".claude/settings.json: does not allow Bash(bin/*)" \
    ".claude/settings.json: no PreToolUse hook runs .claude/hooks/require-bin" \
    ".claude/hooks/session-start is missing or not executable"; do
    grep -qxF "guards: $msg" "${LAST_LOG}" || missed+=" [$msg]"
  done
  [ -z "$missed" ] || die "the settings were not checked:$missed"
}

test_bare_guards() {
  say "guards on a repo with no rules, CLAUDE.md or settings"
  local repo missed=""
  forms_repo
  rm "$repo/.gitignore"
  expect_fail "$repo/tests/guards"
  grep -qx "guards: .gitignore is missing" "${LAST_LOG}" || missed+=" [no .gitignore]"
  grep -qx "guards: .claude/rules holds no rules" "${LAST_LOG}" || missed+=" [no rules]"
  grep -qx "guards: CLAUDE.md is missing" "${LAST_LOG}" || missed+=" [no CLAUDE.md]"
  grep -qx "guards: .claude/settings.json is missing" "${LAST_LOG}" || missed+=" [no settings]"
  mkdir -p "$repo/.claude"
  printf '{ bad\n' >"$repo/.claude/settings.json"
  expect_fail "$repo/tests/guards"
  grep -qx "guards: .claude/settings.json: could not be checked" "${LAST_LOG}" || missed+=" [settings not JSON]"
  jq -n '{permissions: {allow: ["Bash(bin/*)", "Bash(tests/run)"]},
    disableAllHooks: true,
    hooks: {PreToolUse: [
      {matcher: "Read", hooks: [{type: "command", command: "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/require-bin"}]},
      {matcher: "Bash", hooks: [{type: "prompt", command: "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/require-bin"}]}]}}' \
    >"$repo/.claude/settings.json"
  expect_fail "$repo/tests/guards"
  grep -qx "guards: .claude/settings.json: turns every hook off with disableAllHooks" "${LAST_LOG}" ||
    missed+=" [disableAllHooks]"
  grep -qx "guards: .claude/settings.json: no PreToolUse hook runs .claude/hooks/require-bin" "${LAST_LOG}" ||
    missed+=" [hook off Bash]"
  [ -z "$missed" ] || die "the guards passed a repo missing what they require:$missed"
}

test_guards_pins() {
  say "guards parse each Python and Ruby file with the interpreter its nearest pin picks"
  local repo stubs="$WORK/pin-stubs" log="$WORK/pin-log" python
  forms_repo
  mkdir -p "$repo/api/app" "$repo/web/app" "$repo/tool" "$repo/legacy" "$repo/missing" "$stubs"
  python="$(command -v python3)"
  printf '3.11\n' >"$repo/.python-version"
  "$python" -c 'import sys; print("%d.%d" % sys.version_info[:2])' >"$repo/api/.python-version"
  printf '3.0\n' >"$repo/legacy/.python-version"
  printf '9.9\n' >"$repo/missing/.python-version"
  printf 'x = 1\n' >"$repo/api/app/names.py"
  printf 'y = 1\n' >"$repo/tool/run.py"
  printf 'w = 1\n' >"$repo/missing/gone.py"
  ruby -e 'puts RUBY_VERSION' >"$repo/web/.ruby-version"
  printf 'class Point\nend\n' >"$repo/web/app/point.rb"
  printf 'class Report\nend\n' >"$repo/tool/report.rb"
  cat >"$stubs/uv" <<EOF
#!/usr/bin/env bash
if [ "\${1:-} \${2:-}" = "python find" ]; then
  dir=default
  [ "\${3:-}" != --directory ] || dir="\$4"
  [ "\$dir" != ./missing ] || exit 1
  wrapper="$stubs/python-\$(printf '%s' "\$dir" | tr '/.' '__')"
  printf '%s\n' '#!/usr/bin/env bash' "echo \"python \$dir \\\$*\" >>'$log'" "exec '$python' \"\\\$@\"" >"\$wrapper"
  chmod +x "\$wrapper"
  printf '%s\n' "\$wrapper"
  exit 0
fi
exec "$(command -v uv)" "\$@"
EOF
  cat >"$stubs/ruby" <<EOF
#!/usr/bin/env bash
echo "ruby \$PWD \$*" >>'$log'
exec "$(command -v ruby)" "\$@"
EOF
  chmod +x "$stubs/uv" "$stubs/ruby"
  : >"$log"
  run_log env PATH="$stubs:$PATH" "$repo/tests/guards"
  grep -qE "^python \./api .*api/app/names\.py" "$log" ||
    die "a Python file was not parsed with its folder's pinned Python"
  grep -qE "^python \./api .*tool/run\.py" "$log" && die "a Python file outside the pinned folder was parsed with its Python"
  grep -qE "^python \./\. .*tool/run\.py" "$log" || die "a Python file with no nearer pin was not parsed with the root's Python"
  grep -qE "^ruby [^ ]*/web - .*/web/app/point\.rb" "$log" || die "a Ruby file was not parsed from its pinned folder"
  grep -qE "^ruby [^ ]*/web - .*/tool/report\.rb" "$log" && die "a Ruby file outside the pinned folder was parsed from it"
  grep -qE "^ruby [^ ]* - .*/tool/report\.rb" "$log" || die "a Ruby file with no nearer pin was not parsed"
  grep -qxF "guards: missing/.python-version: no installed Python matches 9.9; install it with: uv python install 9.9" \
    "${LAST_LOG}" || die "a pinned Python that is not installed was not named"
  printf 'def a(:\n' >"$repo/api/app/names.py"
  printf 'def a(:\n' >"$repo/legacy/old.py"
  printf '%s\n' '{ "cells": [{ "cell_type": "code", "source": [' '"a = 1\n",' '"def b(:"' '] }] }' >"$repo/api/app/plot.ipynb"
  printf 'def a(\n' >"$repo/web/app/point.rb"
  run_log env PATH="$stubs:$PATH" "$repo/tests/guards"
  grep -qE "api/app/names\.py:1: Python [0-9.]+ \(picked by api/\.python-version\) cannot parse it" "${LAST_LOG}" ||
    die "a Python parse failure did not name the pin that picked its Python"
  grep -qE "api/app/plot\.ipynb:3: Python [0-9.]+ .* cannot parse it" "${LAST_LOG}" ||
    die "a notebook that does not parse was not named by its line"
  grep -qE "legacy/old\.py:1: Python [0-9.]+ \(though legacy/\.python-version pins 3\.0\) cannot parse it" "${LAST_LOG}" ||
    die "a Python parse failure under another version than its pin did not say so"
  grep -qE "web/app/point\.rb:[0-9]+: Ruby [0-9.]+ \(picked by web/\.ruby-version\) cannot parse it" "${LAST_LOG}" ||
    die "a Ruby parse failure did not name the pin that picked its Ruby"
}

test_guards_tools() {
  mac_only test_guards_tools || return 0
  say "guards fail when a tool they run is not installed"
  local repo bin="$WORK/system-bin" msg missed=""
  forms_repo
  scan_plants "$repo"
  printf 'AllCops:\n  NewCops: enable\n' >"$repo/.rubocop.yml"
  printf '{}\n' >"$repo/.claude/settings.json"
  mkdir -p "$bin"
  ln -s /usr/bin/* "$bin/"
  rm -f "$bin/jq" "$bin/ruby" "$bin/python3"
  run_log env PATH="$bin:/bin:/usr/sbin:/sbin" "$repo/tests/guards"
  assert_rc 1 "guards with none of their tools installed"
  for msg in "shellcheck is not installed (brew install shellcheck)" "shfmt is not installed (brew install shfmt)" \
    "markdownlint-cli2 is not installed (brew install markdownlint-cli2)" "jq is not installed (brew install jq)" \
    ".rubocop.yml: ruby is not installed to read it" "python3 is not installed (brew install python)" \
    "ruby is not installed (brew install ruby)"; do
    grep -qxF "guards: $msg" "${LAST_LOG}" || missed+=" [$msg]"
  done
  [ -z "$missed" ] || die "the guards passed without a tool they run:$missed"
}

test_guards_markdownlint() {
  say "guards run markdownlint once and print all it reports"
  local repo stubs="$WORK/markdownlint-stub"
  forms_repo
  printf '# Notes\n' >"$repo/notes.md"
  mkdir -p "$stubs"
  cat >"$stubs/markdownlint-cli2" <<EOF
#!/usr/bin/env bash
printf 'run\n' >>"$stubs/calls"
echo "stand-in: could not parse the config"
exit 2
EOF
  chmod +x "$stubs/markdownlint-cli2"
  run_log env PATH="$stubs:$PATH" "$repo/tests/guards"
  assert_rc 1 "guards whose markdownlint fails"
  grep -qx "stand-in: could not parse the config" "${LAST_LOG}" || die "the guards hid what markdownlint reported"
  assert_eq "$(wc -l <"$stubs/calls" | tr -d ' ')" 1 "the times the guards ran markdownlint"
}

scan_plants() {
  local repo="$1"
  mkdir -p "$repo/.claude/rules" "$repo/bin/_x/lib"
  printf '# Probe\n\nA probe rule.\n' >"$repo/.claude/rules/probe.md"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'npm install' >"$repo/bin/_x/build"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'npm install' >"$repo/bin/_x/dependencies"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'uv run pytest' >"$repo/bin/_x/ci"
  printf '%s\n' '#!/usr/bin/env bash' '' 'packages_check() {' '  return 0' '}' >"$repo/bin/_x/lib/toolchain.sh"
  chmod +x "$repo/bin/_x/build" "$repo/bin/_x/dependencies" "$repo/bin/_x/ci"
  printf '{ "jest": { "testTimeout": 5 } }\n' >"$repo/package.json"
  printf 'test.skip("a", () => {});\ntest("b", () => {}, { timeout: limit });\n' >"$repo/a.test.ts"
  printf 'VALUE = 1\n' >"$repo/value.rb"
  printf 'VALUE = 1\n' >"$repo/value.py"
  mkdir -p "$repo/Tests" "$repo/tests"
  printf 'import Testing\n' >"$repo/Tests/AppTests.swift"
  printf '%s\n' 'import pytest' '' '' '@pytest.mark.timeout(5)' 'def test_a():' '    pass' >"$repo/tests/test_value.py"
  printf 'export default { test: { globals: true } };\n' >"$repo/vitest.config.ts"
  printf '[pytest]\naddopts = -q\n' >"$repo/pytest.ini"
  printf 'max_width = 100\n' >"$repo/rustfmt.toml"
  printf 'source-path=SCRIPTDIR\n' >"$repo/.shellcheckrc"
  printf '[metadata]\nname = app\n' >"$repo/setup.cfg"
  printf '[package]\nname = "app"\n' >"$repo/Cargo.toml"
  printf '{\n' >"$repo/App.xctestplan"
  printf '<Scheme/>\n' >"$repo/App.xcscheme"
}

gap_plants() {
  local repo="$1"
  mkdir -p "$repo/gaps/ini/a" "$repo/gaps/ini/b"
  printf '%s\n' '[pytest]' 'python_files = check_*.py' 'timeout = 300' >"$repo/gaps/ini/pytest.ini"
  printf '%s\n' '[pytest]' 'norecursedirs = slow' 'timeout = 300' >"$repo/gaps/ini/a/tox.ini"
  printf '%s\n' '[tool:pytest]' 'python_functions = check_*' 'timeout = 300' >"$repo/gaps/ini/b/setup.cfg"
  mkdir -p "$repo/gaps/toml/a" "$repo/gaps/toml/b"
  printf '%s\n' '[tool]' 'pytest.ini_options.python_files = ["check_*.py"]' 'pytest.ini_options.timeout = 300' \
    >"$repo/gaps/toml/a/pyproject.toml"
  printf '%s\n' '[tool.pytest]' 'ini_options.python_files = ["check_*.py"]' 'ini_options.timeout = 300' \
    >"$repo/gaps/toml/b/pyproject.toml"
  mkdir -p "$repo/gaps/cargo"
  printf '%s\n' '[package]' 'name = "d"' '[lib]' 'doctest = false' '[[test]]' 'name = "it"' 'harness = true' \
    >"$repo/gaps/cargo/Cargo.toml"
  mkdir -p "$repo/bin/_g" "$repo/bin/_h"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'uv run pytest' 'uv run --no-sync pytest' >"$repo/bin/_g/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'export UV_NO_SYNC=1' 'uv run pytest' >"$repo/bin/_h/test"
  chmod +x "$repo/bin/_g/test" "$repo/bin/_h/test"
  mkdir -p "$repo/bin/_y/lib"
  cat >"$repo/bin/_y/lib/toolchain.sh" <<'EOF'
#!/usr/bin/env bash

packages_check() {
  npm ci
}

check_only() {
  uv sync --locked --offline --check
  cargo fetch --offline --locked
  echo "install it with: npm install -g npm@1"
}
EOF
  mkdir -p "$repo/gaps/pw/e2e"
  printf '%s\n' 'import { test } from "@playwright/test";' '' 'test("home", async ({}, testInfo) => {' '  test.slow();' \
    '  test.setTimeout(LIMIT);' '  testInfo.setTimeout(LIMIT);' '  test.setTimeout(5_000);' '});' \
    >"$repo/gaps/pw/e2e/home.spec.ts"
  mkdir -p "$repo/gaps/js/tests"
  printf '%s\n' 'test("waits", async () => {' '  await vi.waitFor(check, { timeout: WAIT });' '});' \
    >"$repo/gaps/js/tests/wait.test.ts"
  printf '%s\n' 'const options = { timeout: LIMIT };' 'test("slow", options, () => {});' \
    'test("slower", { timeout: LIMIT }, () => {});' 'test("fixed", { timeout: 5_000 }, () => {});' \
    >"$repo/gaps/js/tests/opts.test.ts"
  printf '%s\n' 'test("the test (setup, act, then assert)", () => {});' \
    'test("renders it ({ skip: true }) as plain text", () => {});' 'test("x", () => {}, LIMIT * 2);' \
    >"$repo/gaps/js/tests/name.test.ts"
  mkdir -p "$repo/gaps/heredoc"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'cat <<END-OF-TEXT' 'text' 'END-OF-TEXT' \
    '# a real comment' >"$repo/gaps/heredoc/hyphen.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "cat <<'END-OF-TEXT'" '# not a comment' 'END-OF-TEXT' \
    >"$repo/gaps/heredoc/quoted.sh"
  printf '%s\n' 'QUERY = <<~SQL.squish' '  SELECT 1' 'SQL' '# a real comment' >"$repo/gaps/heredoc/query.rb"
  chmod +x "$repo/gaps/heredoc/hyphen.sh" "$repo/gaps/heredoc/quoted.sh"
  mkdir -p "$repo/gaps/rust/src"
  printf '%s\n' '#[derive(Educe)]' '#[educe(Debug(ignore))]' 'pub struct A;' '' '#[cfg_attr(' '    miri,' '    ignore' ')]' \
    'fn slow() {}' >"$repo/gaps/rust/src/lib.rs"
  mkdir -p "$repo/gaps/py/tests"
  local filter=filterwarnings simple=simplefilter
  printf '%s\n' 'import warnings' '' 'import pytest' '' '' "@pytest.mark.$filter(\"ignore\")" 'def test_a() -> None:' \
    "    warnings.$simple(\"always\")" "    warnings.$filter(action=\"once\")" "    warnings.$simple(\"error\")" \
    >"$repo/gaps/py/tests/test_warn.py"
  mkdir -p "$repo/gaps/swift"
  mkdir -p "$repo/gaps/ruby/views"
  printf '%s\n' '# a comment in Ruby code' 'json.name user.name' >"$repo/gaps/ruby/views/show.json.jbuilder"
  cat >"$repo/gaps/swift/Link.swift" <<'EOF'
let url = "\(base ?? "https://example.com")/v1"
// a real comment
EOF
}

test_guard_gaps() {
  say "guards catch every form of what they scan for"
  local repo path missed=""
  forms_repo
  gap_plants "$repo"
  run_log "$repo/tests/guards"
  assert_rc 1 "guards on the gap plants"
  for path in gaps/ini/pytest.ini gaps/ini/a/tox.ini gaps/ini/b/setup.cfg; do
    grep -qF "guards: $path:2: leaves test files out of pytest's collection" "${LAST_LOG}" || missed+=" [$path:2]"
    grep -qF "guards: $path:3: raises the test time limit" "${LAST_LOG}" || missed+=" [$path:3]"
  done
  for path in gaps/toml/a/pyproject.toml:2 gaps/toml/b/pyproject.toml:2; do
    grep -qF "guards: $path: leaves test files out of pytest's collection" "${LAST_LOG}" || missed+=" [$path]"
  done
  for path in gaps/toml/a/pyproject.toml:3 gaps/toml/b/pyproject.toml:3; do
    grep -qF "guards: $path: raises the test time limit" "${LAST_LOG}" || missed+=" [$path]"
  done
  grep -qF "guards: gaps/cargo/Cargo.toml:" "${LAST_LOG}" && missed+=" [a doctest switch failed as a test target]"
  grep -qF "guards: bin/_g/test:3: uv run syncs the environment" "${LAST_LOG}" || missed+=" [uv run]"
  grep -qF "guards: bin/_y/lib/toolchain.sh:4: installs packages" "${LAST_LOG}" || missed+=" [install in a helper]"
  for path in gaps/pw/e2e/home.spec.ts:4 gaps/pw/e2e/home.spec.ts:5 gaps/pw/e2e/home.spec.ts:6; do
    grep -qF "guards: $path: raises the test time limit" "${LAST_LOG}" || missed+=" [$path]"
  done
  grep -qF "guards: gaps/pw/e2e/home.spec.ts:7:" "${LAST_LOG}" && missed+=" [a plain-number setTimeout failed]"
  for path in gaps/js/tests/opts.test.ts:2 gaps/js/tests/opts.test.ts:3; do
    grep -qF "guards: $path: raises the test time limit" "${LAST_LOG}" || missed+=" [$path]"
  done
  grep -qF "guards: gaps/js/tests/name.test.ts:3: raises the test time limit" "${LAST_LOG}" ||
    missed+=" [a limit after a test name]"
  for path in gaps/heredoc/hyphen.sh:6 gaps/heredoc/query.rb:4; do
    grep -qF "guards: $path: a comment" "${LAST_LOG}" || missed+=" [comment after a heredoc $path]"
  done
  grep -qF "guards: gaps/heredoc/quoted.sh:4:" "${LAST_LOG}" && missed+=" [a quoted heredoc body failed as code]"
  grep -qF "guards: gaps/swift/Link.swift:1:" "${LAST_LOG}" && missed+=" [a string inside interpolation]"
  grep -qF "guards: gaps/rust/src/lib.rs:2: a Rust attribute" "${LAST_LOG}" && missed+=" [an unrelated ignore argument]"
  grep -qF "guards: gaps/rust/src/lib.rs:5: a Rust attribute" "${LAST_LOG}" || missed+=" [a cfg_attr ignore over lines]"
  for path in 6 8 9; do
    grep -qF "guards: gaps/py/tests/test_warn.py:$path: suppression" "${LAST_LOG}" || missed+=" [a warning filter :$path]"
  done
  grep -qF "guards: gaps/py/tests/test_warn.py:10:" "${LAST_LOG}" && missed+=" [an error warning filter failed]"
  grep -qF "guards: gaps/ruby/views/show.json.jbuilder:1: a comment" "${LAST_LOG}" || missed+=" [a comment in a jbuilder view]"
  grep -qF "guards: gaps/swift/Link.swift:2: a comment" "${LAST_LOG}" || missed+=" [a comment after interpolation]"
  for path in gaps/js/tests/wait.test.ts: gaps/js/tests/opts.test.ts:1: gaps/js/tests/opts.test.ts:4: \
    gaps/js/tests/name.test.ts:1: gaps/js/tests/name.test.ts:2:; do
    grep -qF "guards: $path" "${LAST_LOG}" && missed+=" [$path failed as a test limit]"
  done
  for path in bin/_g/test:4 bin/_y/lib/toolchain.sh:8 bin/_y/lib/toolchain.sh:9 \
    bin/_y/lib/toolchain.sh:10; do
    grep -qF "guards: $path" "${LAST_LOG}" && missed+=" [$path failed as an install]"
  done
  grep -qE "^guards: bin/_h/test:[0-9]" "${LAST_LOG}" && missed+=" [bin/_h/test failed as an install]"
  [ -z "$missed" ] || die "the guards passed a gap plant:$missed"
}

test_shellcheck_cache() {
  say "the guards skip shellcheck on a set of scripts that already passed it"
  local repo stub calls real
  repo="$(new_repo)"
  keep "$repo"
  printf '# Project\n' >"$repo/CLAUDE.md"
  printf 'shell\n' >"$repo/.languages"
  copy_listed "$repo" "^(\.|tests/|$GUARD_HELPERS)"
  prime_settings >"$repo/.claude/settings.json"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'true' >"$repo/tool"
  chmod +x "$repo/tool"
  stub="$WORK/stub"
  calls="$WORK/shellcheck-calls"
  real="$(command -v shellcheck)"
  mkdir -p "$stub"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' \
    "if [ \"\${1:-}\" = --version ] && [ -n \"\${FAKE_SHELLCHECK_VERSION:-}\" ]; then" \
    "  echo \"version: \$FAKE_SHELLCHECK_VERSION\"" '  exit 0' 'fi' \
    "[ \"\${1:-}\" = --version ] || echo called >>\"$calls\"" "exec \"$real\" \"\$@\"" >"$stub/shellcheck"
  chmod +x "$stub/shellcheck"
  expect_ok forgetting env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  [ -s "$calls" ] || die "the first guard run did not run shellcheck"
  : >"$calls"
  expect_ok env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  [ ! -s "$calls" ] || die "the guards reran shellcheck on scripts that passed it unchanged"
  printf 'true\n' >>"$repo/tool"
  expect_ok env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  [ -s "$calls" ] || die "the guards skipped shellcheck after a script changed"
  printf 'enable=require-variable-braces\n' >"$repo/.shellcheckrc"
  expect_fail env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  grep -q "SC2250" "${LAST_LOG}" || die "the guards replayed a pass after a .shellcheckrc appeared"
  rm "$repo/.shellcheckrc"
  : >"$calls"
  expect_ok env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" FAKE_SHELLCHECK_VERSION=99 "$repo/tests/guards"
  [ -s "$calls" ] || die "the guards replayed a pass under another shellcheck version"
  mkdir -p "$repo/sourcing"
  printf 'name=app\n' >"$repo/sourcing/vars.env"
  cat >"$repo/sourcing/show.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=vars.env
. "$(dirname "${BASH_SOURCE[0]}")/vars.env"
echo "$name"
EOF
  chmod +x "$repo/sourcing/show.sh"
  expect_ok env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  printf 'other=app\n' >"$repo/sourcing/vars.env"
  expect_fail env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  grep -q "SC2154" "${LAST_LOG}" || die "the guards replayed a pass after a sourced file changed"
  rm -r "$repo/sourcing"
  cat >"$repo/loose" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo $1
EOF
  chmod +x "$repo/loose"
  expect_fail env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  expect_fail env PATH="$stub:$PATH" XDG_CACHE_HOME="$WORK/cache" "$repo/tests/guards"
  grep -q "SC2086" "${LAST_LOG}" || die "the guards cached a shellcheck finding"
}

test_backward_wording() {
  say "guards fail backward-facing wording, not its forward-facing look-alikes"
  local repo
  forms_repo
  cat >"$repo/CLAUDE.md" <<'EOF'
# Project

- A check whose revisit date is in the past fails; renew it.
- Keep each script no longer than the file-size cap.
- Store the key used to encrypt the payload apart from the payload.
- Use the flag the app used to start.
- When a flag is no longer read, delete it.
- Remove a flag that is no longer
  needed.
- Run `bin/ci` again after the fix.
- Restore a record previously archived.
- When we hit the rate limit, wait a minute.
- Give a script ported from another repo its own twin test.
EOF
  run_log "$repo/tests/guards"
  assert_found CLAUDE.md "backward-facing wording" ""
  cat >"$repo/CLAUDE.md" <<'EOF'
# Project

- In the past this ran by hand.
- The hook no longer blocks it.
- Then we hit a bug.
- It changed during PR #12.
- It was formerly manual.
- It was removed in PR 9.
- The gate is slow, and it no
  longer runs.
- When it runs, it no longer waits.
EOF
  run_log "$repo/tests/guards"
  assert_found CLAUDE.md "backward-facing wording" "3 4 5 6 7 8 9 11"
}
