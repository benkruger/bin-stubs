#!/usr/bin/env bash

settings_findings() {
  local root="$1"
  local paths='["bin/**","tests/guards","tests/lib/**","tests/run",".claude/settings.json",".claude/settings.local.json",".claude/hooks/**",".githooks/**"]'
  local gate
  gate="$(jq -c '[.[] | "Edit(/\(.))", "Edit(/.worktrees/*/\(.))"]' <<<"$paths")"
  jq -e --argjson gate "$gate" '$gate - .permissions.deny == []' "$root/starter/.claude/settings.json" >/dev/null ||
    echo "the starter's settings do not deny editing the gate"
  jq -e '.permissions.deny | index("Edit(/.git/ci-passes/**)")' "$root/starter/.claude/settings.json" >/dev/null ||
    echo "the starter's settings do not deny editing the saved passes"
  jq -e --argjson gate "$gate" --slurpfile mine "$root/.claude/settings.json" \
    '(.permissions.deny -= $gate) == $mine[0]' "$root/starter/.claude/settings.json" >/dev/null ||
    echo "this repo's settings are not the starter's less the gate-edit denies"
}

link_findings() {
  local root="$1"
  [ "$(readlink "$root/.claude/hooks")" = ../starter/.claude/hooks ] ||
    echo "this repo's .claude/hooks is not a link to the starter's"
  [ "$(readlink "$root/.claude/skills")" = ../starter/.claude/skills ] ||
    echo "this repo's .claude/skills is not a link to the starter's"
  [ "$(readlink "$root/.claude/rules/rule-authoring.md")" = ../../starter/.claude/rules/rule-authoring.md ] ||
    echo "this repo's rule-authoring.md is not a link to the starter's"
}

test_settings() {
  say "settings"
  local found want plant="$WORK/settings"
  found="$(settings_findings "$BIN_STUBS")"
  [ -z "$found" ] || die "$found"
  mkdir -p "$plant/starter/.claude" "$plant/.claude"
  jq '.permissions.deny -= ["Edit(/tests/guards)"]' "$BIN_STUBS/starter/.claude/settings.json" >"$plant/starter/.claude/settings.json"
  jq '.permissions.allow += ["Bash(extra)"]' "$BIN_STUBS/.claude/settings.json" >"$plant/.claude/settings.json"
  want=$(printf '%s\n' "the starter's settings do not deny editing the gate" \
    "this repo's settings are not the starter's less the gate-edit denies")
  assert_eq "$(settings_findings "$plant")" "$want" "planted settings"
  jq '.permissions.deny -= ["Edit(/.worktrees/*/bin/**)"]' "$BIN_STUBS/starter/.claude/settings.json" >"$plant/starter/.claude/settings.json"
  cp "$BIN_STUBS/.claude/settings.json" "$plant/.claude/settings.json"
  assert_eq "$(settings_findings "$plant")" "the starter's settings do not deny editing the gate" \
    "starter settings that leave a worktree's gate editable"
  jq '.permissions.deny -= ["Edit(/.git/ci-passes/**)"]' "$BIN_STUBS/starter/.claude/settings.json" >"$plant/starter/.claude/settings.json"
  jq '.permissions.deny -= ["Edit(/.git/ci-passes/**)"]' "$BIN_STUBS/.claude/settings.json" >"$plant/.claude/settings.json"
  assert_eq "$(settings_findings "$plant")" "the starter's settings do not deny editing the saved passes" \
    "settings that leave the saved passes editable"
  found="$(link_findings "$BIN_STUBS")"
  [ -z "$found" ] || die "$found"
  mkdir -p "$plant/.claude/hooks" "$plant/.claude/rules" "$plant/.claude/skills"
  printf '# Rule Authoring\n' >"$plant/.claude/rules/rule-authoring.md"
  want=$(printf '%s\n' "this repo's .claude/hooks is not a link to the starter's" \
    "this repo's .claude/skills is not a link to the starter's" \
    "this repo's rule-authoring.md is not a link to the starter's")
  assert_eq "$(link_findings "$plant")" "$want" "planted copies in place of the links"
}

test_scan() {
  say "scan"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  printf 'needle here\n' >"$repo/notes.txt"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "add the needle"
  expect_ok "$repo/bin/scan" refs needle
  grep -q "notes.txt:1:needle here" "${LAST_LOG}" || die "scan refs missed the match"
  grep -q "add the needle" "${LAST_LOG}" || die "scan refs missed the commit"
  expect_ok "$repo/bin/scan" log --oneline
  grep -q "add the needle" "${LAST_LOG}" || die "scan log missed the commit"
  expect_ok "$repo/bin/scan" grep needle
  grep -q "needle here" "${LAST_LOG}" || die "scan grep missed the match"
  expect_ok "$repo/bin/scan" files
  grep -qx "notes.txt" "${LAST_LOG}" || die "scan files missed the file"
  expect_fail "$repo/bin/scan" sideways
  grep -q "usage: bin/scan" "${LAST_LOG}" || die "scan printed no usage"
  local args parts
  printf '%s\n' '#!/usr/bin/env bash' "touch \"$WORK/ran\"" "cat \"\$1\"" >"$WORK/marker"
  chmod +x "$WORK/marker"
  for args in "log -1 --output=$WORK/out" "log -1 --output $WORK/out" "log -1 -p --ext-diff" \
    "grep --pre $WORK/marker needle" "grep --pre=$WORK/marker needle" "grep --hostname-bin=$WORK/marker needle" \
    "log -1 --decorate-refs -- --output=$WORK/out" "grep -e -- --pre=$WORK/marker needle"; do
    read -ra parts <<<"$args"
    run_log "$repo/bin/scan" "${parts[@]}"
    assert_rc 2 "bin/scan $args"
    grep -q "runs a program or writes a file" "${LAST_LOG}" || die "bin/scan ran: $args"
  done
  printf -- '--pre=%s\n' "$WORK/marker" >"$WORK/rgrc"
  expect_ok env RIPGREP_CONFIG_PATH="$WORK/rgrc" "$repo/bin/scan" grep needle
  [ ! -e "$WORK/out" ] && [ ! -e "$WORK/ran" ] || die "bin/scan wrote a file or ran a program it was handed"
}

test_root_format() {
  say "repo-level format"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'if true;then' 'echo   "messy"' 'fi' >"$repo/messy"
  chmod +x "$repo/messy"
  printf '%s\n' 'if true;then' 'echo   "sourced"' 'fi' >"$repo/sourced.sh"
  printf '%s\n' '# Notes' '' '#Heading without a space' >"$repo/notes.md"
  expect_fail "$repo/bin/format" --check
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "format --check passed an unformatted script"
  grep -q "sourced.sh" "${LAST_LOG}" || die "format --check skipped a .sh file with no shebang"
  grep -qx "if true;then" "$repo/messy" || die "bin/format --check rewrote the script"
  grep -qx "#Heading without a space" "$repo/notes.md" || die "bin/format --check rewrote the Markdown"
  mkdir -p "$repo/a/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'true' >"$repo/a/test/run"
  chmod +x "$repo/a/test/run"
  expect_ok "$repo/bin/format" a/test/run
  grep -qE '^  suite +: SKIP$' "${LAST_LOG}" || die "bin/format on an app's file ran the repo-level formatter"
  grep -qx "if true;then" "$repo/messy" || die "bin/format on an app's file rewrote a repo-level script"
  printf '#Heading\n' >"$repo/a/README.md"
  expect_ok "$repo/bin/format" a/README.md
  grep -qx "# Heading" "$repo/a/README.md" || die "bin/format left an app's Markdown file unformatted"
  mkdir -p "$repo/tests"
  printf '%s\n' 'if true;then' 'echo   "tests"' 'fi' >"$repo/tests/x.sh"
  expect_ok "$repo/bin/format" tests
  grep -qx "if true; then" "$repo/tests/x.sh" || die "bin/format left a folder it was given unformatted"
  grep -qx "if true;then" "$repo/messy" || die "bin/format tests rewrote a script outside it"
  rm -r "$repo/tests"
  expect_ok "$repo/bin/format" notes.md
  assert_eq "$(row_of suite "$(summary)")" "PASS" "bin/format on a repo-level file"
  grep -qx "#Heading without a space" "$repo/notes.md" && die "bin/format notes.md left it unformatted"
  grep -qx "if true;then" "$repo/messy" || die "bin/format notes.md rewrote a script it was not given"
  printf '%s\n' '# Notes' '' '#Heading without a space' >"$repo/notes.md"
  printf '%s\n' '# Notes' '' '#Heading without a space' >"$repo/#notes.md"
  expect_ok "$repo/bin/format" "#notes.md"
  grep -qx "#Heading without a space" "$repo/#notes.md" && die "bin/format left a Markdown file named #... unformatted"
  rm "$repo/#notes.md"
  rm -r "$repo/a"
  printf '{ broken\n' >"$repo/.markdownlint.jsonc"
  expect_fail "$repo/bin/format"
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "format hid a markdownlint failure"
  rm "$repo/.markdownlint.jsonc"
  expect_ok "$repo/bin/format"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "format runs the repo-level formatter"
  grep -qx "if true; then" "$repo/messy" || die "bin/format did not reformat the script"
  grep -qx "if true; then" "$repo/sourced.sh" || die "bin/format did not reformat a .sh file with no shebang"
  grep -qx "## Heading without a space" "$repo/notes.md" ||
    grep -qx "# Heading without a space" "$repo/notes.md" ||
    die "bin/format did not fix the Markdown"
}

make_stub() {
  cat >"$1/$2" <<'EOF'
#!/usr/bin/env bash
printf '%s %s\n' "$(basename "$0")" "$*" >>"$STUB_LOG"
EOF
  chmod +x "$1/$2"
}

open_repo() {
  local lang tool
  repo="$(new_repo)"
  keep "$repo"
  stubs="$repo/.stubs"
  home="$repo/.home"
  log="$repo/stub.log"
  mkdir -p "$stubs" "$home"
  for tool in npm bundle curl open; do
    make_stub "$stubs" "$tool"
  done
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  for lang in typescript javascript rails; do
    stub_npm_install "$repo/$lang"
  done
  printf '{}\n' >"$repo/typescript/package.json"
  printf '{}\n' >"$repo/typescript/tsconfig.json"
  printf '{}\n' >"$repo/javascript/package.json"
  printf "source 'https://rubygems.org'\n" >"$repo/rails/Gemfile"
}

test_open_routing() {
  say "bin/open runs the open script of the one app it names"
  local repo stubs home log
  open_repo
  mkdir -p "$repo/py"
  printf '[project]\nname = "py"\n' >"$repo/py/pyproject.toml"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" py
  assert_rc 2 "bin/open on an app with no open script"
  grep -qx "bin/open: a python app has no bin/open" "${LAST_LOG}" || die "bin/open did not say the app has no open"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open"
  assert_rc 2 "bin/open with no app at the root"
  grep -q "^usage: bin/open \[app\] \[args...\]" "${LAST_LOG}" || die "bin/open with no app gave no usage"
}

test_open_typescript() {
  say "typescript bin/open"
  local repo stubs home log
  open_repo
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" typescript
  assert_rc 0 "typescript bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "typescript bin/open ran the wrong command"
}

test_open_javascript() {
  say "javascript bin/open"
  local repo stubs home log
  open_repo
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" javascript
  assert_rc 0 "javascript bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "javascript bin/open ran the wrong command"
}

test_open_rails() {
  say "rails bin/open"
  local repo stubs home log tries
  open_repo
  run_log env PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" PORT=4001 "$repo/bin/open" rails
  assert_rc 0 "rails bin/open"
  grep -qx "bundle exec rails server -b 127.0.0.1 -p 4001" "$log" || die "rails bin/open ran the wrong command"
  tries=0
  until grep -qx "open http://127.0.0.1:4001" "$log"; do
    tries=$((tries + 1))
    [ "$tries" -lt 50 ] || die "rails bin/open never opened the browser"
    sleep 0.1
  done
}

qa_repo() {
  local lang playwright
  repo="$(new_repo)"
  keep "$repo"
  stubs="$repo/.stubs"
  home="$repo/.home"
  log="$repo/stub.log"
  mkdir -p "$stubs" "$home"
  cat >"$stubs/bundle" <<'EOF'
#!/usr/bin/env bash
printf 'bundle %s\n' "$*" >>"$STUB_LOG"
[ "$1" = exec ] || exit 0
printf 'coverage %s %s\n' "${BIN_COVERAGE_PATH:-}" "${RUBYOPT:-}" >>"$STUB_LOG"
[ -z "${QA_WARN:-}" ] || echo "DEPRECATION WARNING: an old call"
[ -z "${QA_FAIL:-}" ] || exit 1
[ -z "${QA_COVERAGE:-}" ] || echo "${QA_SUMMARY:-1 runs, 1 assertions, 0 failures, 0 errors, 0 skips}"
[ -z "${QA_COVERAGE:-}" ] || exit 2
EOF
  chmod +x "$stubs/bundle"
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  for lang in typescript javascript; do
    stub_npm_install "$repo/$lang"
    mkdir -p "$repo/$lang/node_modules/.bin"
    playwright="$repo/$lang/node_modules/.bin/playwright"
    cat >"$playwright" <<'EOF'
#!/usr/bin/env bash
printf 'playwright %s\n' "$*" >>"$STUB_LOG"
[ "$1" = test ] || exit 0
results=test-results
while [ "$#" -gt 0 ]; do
  [ "$1" != --output ] || results="$2"
  [ "$1" != --config ] || cat "$2" >>"$STUB_LOG"
  shift
done
mkdir -p "$results" "${PLAYWRIGHT_HTML_OUTPUT_DIR:-playwright-report}"
printf '{}\n' >"$results/.last-run.json"
printf '<html>\n' >"${PLAYWRIGHT_HTML_OUTPUT_DIR:-playwright-report}/index.html"
[ -z "${QA_WARN:-}" ] || echo "Warning: a slow page"
[ -z "${QA_FAIL:-}" ] || exit 1
EOF
    chmod +x "$playwright"
  done
  printf '{}\n' >"$repo/typescript/package.json"
  printf '{}\n' >"$repo/typescript/tsconfig.json"
  printf '{}\n' >"$repo/javascript/package.json"
  mkdir -p "$repo/rails"
  printf "source 'https://rubygems.org'\n" >"$repo/rails/Gemfile"
}

test_qa_routing() {
  say "bin/qa runs the qa script of the one app it names"
  local repo stubs home log
  qa_repo
  run_log "$repo/bin/qa"
  assert_rc 2 "bin/qa with no app"
}

test_qa_typescript() {
  say "typescript bin/qa"
  local repo stubs home log
  qa_repo
  qa_playwright typescript
  rm "$repo/typescript/node_modules/.bin/playwright"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" typescript
  assert_rc 1 "an app with no Playwright"
  grep -q "this app has no Playwright" "${LAST_LOG}" || die "bin/qa ran with no Playwright"
}

test_qa_javascript() {
  say "javascript bin/qa"
  local repo stubs home log
  qa_repo
  qa_playwright javascript
}

qa_playwright() {
  local lang="$1" out
  : >"$log"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang" e2e/home.spec.ts
  assert_rc 0 "$lang bin/qa"
  grep -qx "playwright install chromium" "$log" || die "$lang bin/qa did not install Chromium"
  grep -qE "^playwright test --output .+/test-results --config .+/playwright.config.mjs e2e/home.spec.ts$" "$log" ||
    die "$lang bin/qa did not run Playwright on the spec"
  grep -qE "^export default \{ testDir: \".+/$lang/e2e\" \};$" "$log" ||
    die "$lang bin/qa with no Playwright config did not keep Playwright to e2e/"
  out="$(sed -n 's|^playwright test --output \(.*\)/test-results .*|\1|p' "$log")"
  [ ! -e "$out" ] || die "$lang bin/qa left its Playwright output in $out after a passing run"
  [ ! -e "$repo/$lang/test-results" ] && [ ! -e "$repo/$lang/playwright-report" ] ||
    die "$lang bin/qa left Playwright's output in the app"
  printf 'export default {};\n' >"$repo/$lang/playwright.config.ts"
  : >"$log"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 0 "$lang bin/qa with a Playwright config"
  grep -qE "^playwright test --output .+/test-results$" "$log" ||
    die "$lang bin/qa with a Playwright config did not leave Playwright to it"
  rm "$repo/$lang/playwright.config.ts"
  run_log env CI=1 QA_WARN=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on a run that printed a warning"
  grep -q "bin/qa: the run printed a warning" "${LAST_LOG}" || die "$lang bin/qa passed a warning"
  run_log env CI=1 QA_FAIL=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on a failing end-to-end test"
  out="$(sed -n "s|^bin/qa: an end-to-end test failed; Playwright's results and report are in ||p" "${LAST_LOG}")"
  [ -n "$out" ] && [ -f "$out/playwright-report/index.html" ] && [ -f "$out/test-results/.last-run.json" ] ||
    die "$lang bin/qa on a failing end-to-end test did not keep Playwright's report and name its folder"
  [[ "$out" == "$BIN_TMP_HOME"/kept/qa.?????? ]] || die "$lang bin/qa kept Playwright's report outside $BIN_TMP_HOME/kept: $out"
  rm -r "$out"
  [ ! -e "$repo/$lang/test-results" ] && [ ! -e "$repo/$lang/playwright-report" ] ||
    die "$lang bin/qa left Playwright's output in the app"
}

test_qa_rails() {
  say "rails bin/qa"
  local repo stubs home log
  qa_repo
  : >"$log"
  run_log env PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails test/system/home_test.rb
  assert_rc 0 "rails bin/qa"
  grep -qx "bundle exec rails test:system test/system/home_test.rb" "$log" || die "rails bin/qa did not run the system tests"
  grep -q "^coverage $BIN_TMP_RUN/.*/coverage .*-rcoverage_home$" "$log" ||
    die "rails bin/qa did not send SimpleCov's results to the run folder"
  run_log env QA_COVERAGE=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 0 "rails bin/qa on system tests that cover less than SimpleCov's minimum"
  run_log env QA_COVERAGE=1 QA_SUMMARY="2 runs, 2 assertions, 1 failures, 0 errors, 0 skips" PATH="$stubs:$PATH" \
    HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 2 "rails bin/qa on a failing system test that also misses SimpleCov's minimum"
  grep -q "bin/qa: a system test failed" "${LAST_LOG}" || die "rails bin/qa passed a failing test SimpleCov's exit hid"
  run_log env QA_FAIL=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 1 "rails bin/qa on a failing system test"
  grep -q "bin/qa: a system test failed" "${LAST_LOG}" || die "rails bin/qa passed a failing system test"
  run_log env QA_WARN=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 1 "rails bin/qa on a run that printed a warning"
  grep -q "bin/qa: the run printed a warning" "${LAST_LOG}" || die "rails bin/qa passed a warning"
}

test_starter() {
  say "starter in a fresh repo"
  local repo lang probe token form line
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$BIN_STUBS/starter" "$repo"
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  for lang in typescript javascript python rails rust ios shell; do
    copy_dir "$BIN_STUBS/$lang/.claude" "$repo/.claude"
  done

  local check_probe="$WORK/check-probe"
  mkdir -p "$repo/checks"
  cat >"$repo/checks/probe" <<EOF
#!/usr/bin/env bash
set -euo pipefail
revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)
[[ "\$(date +%F)" < "\$revisit" ]]
[ ! -e "\${PROBE_FILE:?}" ]
EOF
  chmod +x "$repo/checks/probe"
  export PROBE_FILE="$check_probe"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "starter suite through bin/ci"
  in_run "$WORK/starter-tmp" expect_ok "$repo/tests/run"
  [ -z "$(left_in "$WORK/starter-tmp")" ] || die "the starter's tests/run left temp files: $(left_in "$WORK/starter-tmp")"
  touch "$check_probe"
  expect_fail "$repo/bin/ci"
  grep -q "checks/probe failed" "${LAST_LOG}" || die "a failing check did not fail bin/ci"
  unset PROBE_FILE
  rm -f "$check_probe"
  rm -r "$repo/checks"

  local cfg="$repo/cfg" cov="$repo/coverage-config" msg
  mkdir -p "$cov/ok/test"
  plant_ok_configs "$cfg/ok"
  printf "require 'simplecov'\nSimpleCov.start do\n  enable_coverage :branch\n  minimum_coverage line: 100, branch: 100\nend\n" >"$cov/ok/test/test_helper.rb"
  printf '{ "defaultOptions": { "codeCoverage": true } }\n' >"$cov/ok/App.xctestplan"
  printf '# Probe\n\nA probe rule.\n' >"$repo/.claude/rules/probe.md"
  run_log "$repo/bin/stamp-rules"
  assert_rc 2 "bin/stamp-rules with no rule file"
  grep -q "audited:" "$repo/.claude/rules/probe.md" && die "bin/stamp-rules with no rule file stamped a rule"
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
  rm -r "$cfg/ok" "$cov/ok"

  {
    printf '# Notes\n\n'
    head -c 70000 /dev/zero | tr '\0' 'a'
    printf '\n'
  } >"$repo/big.md"

  probe="$repo/probe.py"
  token="no"
  token+="qa"
  printf 'value = 1  # %s\n' "$token" >"$probe"
  {
    printf '%s\n' '{' ' "cells": [' '  {"cell_type": "markdown", "source": ["# Title\n"]},' '  {' \
      '   "cell_type": "code",' '   "source": ['
    for form in "ruff: $token" "flake8: $token" "fmt: off" "fmt: on" "fmt: skip" "yapf: disable" "yapf: enable" \
      "isort: skip_file" "isort: off" "ruff: isort: skip" "isort: skip"; do
      printf '    "import os  # %s\\n",\n' "$form"
    done
    printf '    "import os  \134u0023 %s\\n",\n' "$token"
    printf '%s\n' "    \"x = '#'\\n\"" '   ]' '  }' ' ]' '}'
  } >"$repo/analysis.ipynb"
  mkdir -p "$repo/quiet"
  form="ign"
  form+="ore"
  {
    printf '%s\n' 'import warnings' 'import pytest' '' "with warnings.catch_warnings(action=\"$form\"):" '    pass'
    printf '%s\n' "warnings.filterwarnings(category=DeprecationWarning, action=\"$form\")"
    printf '%s\n' 'warnings.simplefilter(' "    \"$form\"," '    DeprecationWarning,' ')'
    printf '%s\n' 'pytestmark = pytest.mark.filterwarnings(' "    \"$form::UserWarning\"" ')'
    printf '%s\n' 'warnings.simplefilter("error")' 'warnings.filterwarnings(action="error::DeprecationWarning")'
    printf '%s\n' 'with warnings.catch_warnings(record=True):' '    pass' "mode = \"$form\"" 'warnings.simplefilter(mode)'
    printf '%s\n' 'from warnings import catch_warnings, simplefilter as quiet' 'hush = warnings.filterwarnings' \
      'warnings.resetwarnings()' "warnings.filters.insert(0, (\"$form\", None, Warning, None, 0))" \
      "warnings._setoption(\"$form::DeprecationWarning\")" 'getattr(warnings, "simplefilter")' \
      "@pytest.mark.filterwarnings(\"error::UserWarning\", \"$form::DeprecationWarning\")" 'def test_a(monkeypatch):' \
      '    monkeypatch.setattr(warnings, "warn", print)' 'patched = mock.patch("warnings.warn")' \
      "warnings.simplefilter(\"error\" if STRICT else \"$form\")" 'warnings.warn = print' \
      'DOC = """Call warnings.simplefilter to quiet a run."""' 'warnings.warn("plain")' 'from warnings import filterwarnings'
  } >"$repo/quiet/test_quiet.py"
  local q='\"' nl='\n'
  printf '%s\n' '{' ' "cells": [' "  {\"cell_type\": \"markdown\", \"source\": [\"warnings.simplefilter(${q}$form${q})$nl\"]}," \
    '  {"cell_type": "code", "source": [' "   \"import warnings$nl\"," "   \"warnings.simplefilter(${q}$form${q})$nl\"," \
    "   \"warnings.simplefilter($nl\"," "   \"    ${q}$form${q},$nl\"," "   \")$nl\"," \
    "   \"warnings.simplefilter(${q}error${q})$nl\"" '  ]}' ' ]' '}' >"$repo/quiet/quiet.ipynb"
  printf '%s\n' '[tool.pytest.ini_options]' "filterwarnings = [\"$form::DeprecationWarning\"]" >"$repo/quiet/pyproject.toml"
  sed -e "s/@I@/$form/g" >"$repo/quiet/test_routes.py" <<'EOF'
import os, warnings as w
import importlib
import sys
import _warnings
from pytest import mark as m
from warnings import catch_warnings, simplefilter; hush = simplefilter
w.filters.insert(0, ("@I@", None, Warning, None, 0))
mod = w
sys.modules["warnings"].filters.clear()
vars(w)["filters"].clear()
target = importlib.import_module("warnings")
w._processoptions(["@I@"])
_warnings.filters.clear()
@m.filterwarnings("error", "@I@::DeprecationWarning")
def test_a():
    pass
with w.catch_warnings(**QUIET):
    pass
label, _ = f"{names["a"]}", w.simplefilter(mode)
w \
    .filters.clear()
raise ValueError(f"{action!r} is not an action simplefilter may take here")
w.warn("plain", stacklevel=2)
report = check(w=True)
EOF
  printf '%s\n' '#!/usr/bin/env python3' 'import warnings' 'warnings.resetwarnings()' >"$repo/quiet/pytool"

  plant_bad_configs "$cfg/bad" "$repo"
  plant_guard_branches "$repo"

  local skips="$repo/skips"
  plant_skips "$skips"

  plant_timeouts "$repo/timeouts"
  mkdir -p "$repo/vt"
  printf '%s\n' 'export default {' '  test: {' '    include: ["tests/**/*.test.ts"],' '    testNamePattern: "fast",' \
    '    globals: true,' '    coverage: { exclude: ["x"] },' '  },' '  optimizeDeps: { exclude: ["x"] },' '};' \
    >"$repo/vt/vitest.config.ts"
  printf '{ "scripts": { "test": "node --test --test-skip-pattern=hidden", "lint": "biome lint" } }\n' >"$repo/vt/package.json"
  mkdir -p "$repo/vt2" "$repo/vt3"
  printf '%s\n' 'import { mergeConfig } from "vitest/config";' 'import shared from "./vitest.shared";' \
    'export default mergeConfig(shared, { test: { globals: true } });' >"$repo/vt2/vitest.config.ts"
  printf 'export default { test: { exclude: ["tests/red.test.ts"] } };\n' >"$repo/vt2/vitest.shared.ts"
  printf '{ "scripts": { "t": "node --test --test-rerun-failures", "c": "node --config-file=n.json --test" } }\n' \
    >"$repo/vt2/package.json"
  printf 'node-options=--test-skip-pattern=slow\n' >"$repo/vt2/.npmrc"
  printf '{ "testRunner": { "test-skip-pattern": "slow" } }\n' >"$repo/vt2/node.config.json"
  printf '%s\n' 'const test = { exclude: [] };' 'export default { test };' 'export const quoted = { "test": { "dir": "x" } };' \
    >"$repo/vt3/vitest.config.ts"

  mkdir -p "$cov/bad/test" "$cov/bad/App.xcodeproj/xcshareddata/xcschemes"
  printf "require 'simplecov'\nSimpleCov.start do\n  minimum_coverage line: 90, branch: 100\n  add_filter 'app/payments'\nend\n" >"$cov/bad/test/test_helper.rb"
  printf '{ "defaultOptions": { "codeCoverage": false } }\n' >"$cov/bad/App.xctestplan"
  printf '<TestAction onlyGenerateCoverageForSpecifiedTargets = "YES">\n' >"$cov/bad/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme"
  printf 'export default {\n  test: { coverage: { ignoreClassMethods: ["area"] } },\n};\n' >"$cov/bad/vitest.config.ts"

  mkdir -p "$repo/web/dist" "$repo/web/bin" "$repo/bin/_root" "$repo/rails/vendor/bundle/ruby"
  printf 'x\n' >"$repo/web/dist/app.js"
  git -C "$repo" add -f web/dist/app.js
  printf 'x = 1\n' >"$repo/rails/vendor/bundle/ruby/gem.rb"
  git -C "$repo" add -f rails/vendor/bundle/ruby/gem.rb
  printf 'TN:\n' >"$repo/web/lcov.info"
  printf '{}\n' >"$repo/web/app.tsbuildinfo"
  cp "$repo/.gitignore" "$repo/gitignore.keep"
  grep -vx 'coverage/' "$repo/gitignore.keep" >"$repo/.gitignore"
  rm "$repo/gitignore.keep"
  printf '#!/usr/bin/env bash\nset -euo pipefail\n' >"$repo/web/bin/ci"
  printf '#!/usr/bin/env bash\nset -euo pipefail\n' >"$repo/bin/_root/test"
  chmod +x "$repo/web/bin/ci" "$repo/bin/_root/test"

  printf 'npm install\n' >>"$repo/bin/_typescript/build"
  printf 'bundle lock\n' >>"$repo/bin/_rails/build"
  printf 'cargo generate-lockfile\n' >>"$repo/bin/_rust/build"
  printf 'xcodebuild -resolvePackageDependencies\n' >>"$repo/bin/_ios/build"
  printf 'npm --prefix "app" install\n' >>"$repo/bin/_javascript/build"
  printf 'uv --directory app sync\n' >>"$repo/bin/_python/build"
  printf 'cargo --locked fetch\n' >>"$repo/bin/_rust/lint"
  printf 'bundle --verbose install\n' >>"$repo/bin/_rails/lint"
  printf 'swift package --package-path app resolve\n' >>"$repo/bin/_ios/lint"
  printf 'uv sync\n' >>"$repo/bin/_python/dependencies"
  sed 's/^npm update$/npm ci/' "$BIN_STUBS/bin/_typescript/dependencies" >"$repo/bin/_typescript/dependencies"
  grep -v packages_check "$BIN_STUBS/bin/_python/lint" >"$repo/bin/_python/lint"

  local notes="$repo/comment-plants" plant expected actual
  mkdir -p "$notes"
  cat >"$notes/a.ts" <<'EOF'
const a = 'x // y';
const b = "/* no */";
const c = `t ${[1].map((e) => `${e}//`)} // still`;
const r = /\/\/[/]x/u;
const q = 1 / 2 / 3;
// flagged
const z = 1; /* flagged */
const s = 'x\'y';
const h = total! / 2; // flagged after a non-null division
const k = list[0]! / 4; // flagged after an indexed non-null division
const m = (f())! / 3; // flagged after a call's non-null division
const t = ok ? /\/\//u : null;
const p = n++ / 2; // flagged after a postfix increment
const pp = count$! / 2; // flagged after a dollar name
const o = obj.of / 2; // flagged after a keyword property
EOF
  cat >"$notes/c.tsx" <<'EOF'
export const A = () => <p>see https://example.com</p>;
export const B = () => <div>a</div>; // flagged
export const C = () => (
  <ul className="x">
    <li>don't // stop</li>
    {/* flagged */}
    <Item render={() => <b>//</b>} />
  </ul>
);
export const D = <T extends unknown>(v: T) => v; // flagged
export const F = <T = string,>(v: T) => v; // flagged
export const G = <const T,>(v: T) => v; // flagged
export const E = <>frag // text</>;
// flagged
EOF
  cat >"$notes/s.sh" <<'EOF'
#!/usr/bin/env bash
# shellcheck source=lib.sh
echo "${#arr[@]} $# \#"
x=1 # flagged
cat <<'INNER'
# inside heredoc
INNER
echo 'a # b'
# flagged
echo "x <<END"
# flagged after a quoted heredoc marker
y=$'it\'s' # flagged
z=$'a\nb'
# flagged
cat <<eof
# lowercase heredoc body
eof
read -r w <<<word
# flagged after a here-string
[ -z "$(grep -vE "^(#|$)" f)" ] || echo found
n="$(( $(wc -l <f) + 1 )) #"
echo "$(printf '%s' "a
#b")" # flagged
mask=$((1 << 4))
# flagged after a shift
((mask <<= 1))
# flagged after a shift assignment
let 'mask <<= 1'
# flagged after let
echo $[1 << 2]
# flagged after an old arithmetic shift
((mask++)); cat <<DOC
# heredoc body after arithmetic
DOC
mail -s "Please let us know" "$1" <<MSG
# heading in a mail body
MSG
grep -c '((' "$1" >/dev/null || cat <<MSG
# heading after a quoted paren
MSG
echo $(((1 + (2)) << 2))
# flagged after nested arithmetic
echo "${arr[1 << 2]}"
# flagged after a subscript shift
bits[1 << 2]=y
# flagged after an assignment subscript
cat <<"E"ND
# body of an oddly quoted delimiter
END
# flagged after an oddly quoted delimiter
cat <<END
  END
# still body before the exact delimiter
END
# flagged after the exact delimiter
EOF
  cat >"$notes/r.rb" <<'EOF'
# frozen_string_literal: true
x = "#{y}" # flagged
# coding: not a magic comment, so flagged
=begin flagged
flagged
=end flagged
z = <<~TEXT
  # body
TEXT
a = "#"
b = 'x#y' =~ /#/
c = [1].map { |v| v / 2 } # flagged
d = 'x' if 'y'.match?(/[#]/)
# flagged
n = 'it\'s'
# flagged after an escaped quote
q = %q(say "hi" (now) it's)
# flagged after a nested percent literal
rr = %r{/'\w{2}'}
# flagged after a nested percent regex
w = %r{\A/\d{2}#\z}
pi = %Q(#{")"} x)
# flagged after an interpolated percent literal
pw = %W[#{"]"} a] # flagged after an interpolated word list
pq = %q(#{"}) # flagged after a plain percent literal
rest = path.sub(/\A#{Regexp.escape("src/")}/, "")
# flagged after a slash regex interpolating a slash
s = <<~`SH`
  echo it's # body
SH
# flagged after a command heredoc
EOF
  cat >"$notes/p.py" <<'EOF'
s = "# not"
t = """
# inside
"""
x = 1  # flagged
# flagged
NAME = 'it\'s'
# flagged after an escaped quote
HELP = """Use a 5" screw."""
# flagged after a triple quote holding one quote
DOC = '''it's \''' still''' # flagged
NAME2 = f"{"it's"}"
# flagged after a reused quote in a field
PLAYLIST = f"Playlist: {", ".join([
    "a",  # flagged inside a field
])}"
HEX = f"{n:#x}"
HEADING = f"{"#" * 2} title"
TRIPLE = f'''{ {"k": "#"}["k"] } {{#}}'''
EOF
  printf '%s\n' 'a = "#"' '# flagged' 'b = 1 # flagged' "help = '''it's'''" '# flagged' 'doc = """a " b"""' \
    '# flagged' "path = '''C:\\''' # flagged" 'str7 = """"This," she said, "is just a pointless statement.""""' \
    '# flagged' "str = ''''That,' she said, 'is still pointless.''''" '# flagged' >"$notes/t.toml"
  printf '%s\n' 'url: http://x#y' 'key: "a # b"' '# flagged' 'c: d # flagged' "name: Ben's app" 'e: f # flagged' \
    'notice: |' '  Order #1 shipped' '  # body text' '' '  more' 'list:' '  - >-' '    item #2' 'g: h # flagged' \
    'steps:' '  - run: |' '      echo hi' '    name: x # flagged' '  - run: >' '      fold' '    env: y # flagged' \
    'tagged: !!str |' '  Order #2 shipped' 'anchored: &a |' '  Order #3 shipped' "title: 'it''s # not a comment'" \
    "list2: ['a''b # not', 'c']" "real: 'x''y' # flagged" "flow: {k: 'it''s # not'}" >"$notes/y.yml"
  printf '%s\n' '// swift-tools-version: 6.0' 'import PackageDescription' '/// flagged' 'let s = "// no"' \
    'let doc = """' '  see http://example.com' '  """' '// flagged' >"$notes/Package.swift"
  printf '%s\n' '// swift-tools-version: 6.0 flagged outside Package.swift' 'export const b = 1;' >"$notes/b.ts"
  printf '%s\n' '//! flagged' "fn f<'a>(s: &'a str) -> &'a str { s }" 'const U: &str = "http://x";' '/// flagged' \
    "fn g() -> &'static str { \"x\" } // flagged" "const C: char = '\"';" '// flagged' \
    'const M: &str = "first' 'second // not a comment";' '// flagged' \
    'pub const BODY: &str = r#"{"url": "http://example.com"}"#;' 'const P: &str = r"C:\dir\";' \
    'const Q: &str = "x // y";' 'const R: &[u8] = br##"a "# // b"##;' '// flagged' \
    'fn h(t: &str) -> Result<u32, std::num::ParseIntError> { Ok(t.parse::<u32>()? / 2) } // flagged' \
    'async fn w() -> u32 { fetch().await / 2 } // flagged after an await division' >"$notes/lib.rs"
  printf '%s\n' 'let body = #"{"url": "http://example.com"}"#' 'let multi = #"""' '  "x" // inside' '  """#' \
    'let deep = ##"a "# // b"##' '// flagged' 'let half = value! / 2 // flagged' 'let esc = """' '    a \""" b' \
    '    """' '// flagged' 'let m = try? /\d+/.wholeMatch(in: s) // flagged after a try regex' \
    'let n = try! /a\//.wholeMatch(in: s)' 'let k = try /\d+/.wholeMatch(in: s) // flagged after a bare try regex' \
    'let u = #/https?://.+/#' >"$notes/Body.swift"
  printf '%s\n' 'a { background: url(http://x); }' '/* flagged */' >"$notes/s.css"
  printf '%s\n' '# flagged' 'dist/' >"$notes/.gitignore"
  printf '%s\n' '# flagged' 'source-path=SCRIPTDIR' >"$notes/shellcheckrc"
  printf '%s\n' '#!/usr/bin/env python3' 'value = "#"  # flagged' >"$notes/pytool"
  printf '%s\n' '#!/usr/bin/env ruby' '# flagged' "puts '#'" >"$notes/rbtool"
  printf '%s\n' '#!/bin/sh' 'echo "#" # flagged' >"$notes/shtool"
  printf '%s\n' 'no shebang' '# not a comment here' >"$notes/plain"
  printf '%s\n' 'if then' '# hidden behind a parse error' >"$notes/broken.sh"
  printf '%s\n' 'if then' >"$notes/hashless.sh"
  cat >"$notes/zshtool" <<'EOF'
#!/bin/zsh
x=$((1 << 4))
# flagged after a zsh shift
let y=2<<1
# flagged after a let shift
z=$[1 << 2] # flagged after an old arithmetic shift
x2=$((1 +
  2 << 3))
# flagged after a multi-line arithmetic shift
print ${a[1<<1]}
# flagged after a subscript shift
mail -s "please let us know" ops@example.com <<NOTE
# body, not a comment
NOTE
# flagged after a heredoc whose subject says let
EOF

  {
    printf '# Long\n\n'
    for _ in $(seq 1 45); do printf -- '- line\n'; done
  } >"$repo/.claude/rules/long.md"
  printf '# Unstamped\n\nAn unstamped rule.\n' >"$repo/.claude/rules/unstamped.md"
  perl -pi -e 's/A probe rule/A changed rule/' "$repo/.claude/rules/probe.md"
  plant_bad_rules "$repo"
  plant_bad_claude "$repo"

  printf '%s\n' '#!/usr/bin/env bash' 'echo "loose"' >"$repo/bin/loose"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'if true;then' 'echo   "messy"' 'fi' >"$repo/bin/messy"
  chmod +x "$repo/bin/loose" "$repo/bin/messy"
  mkdir -p "$repo/lib"
  printf '%s\n' '#!/usr/bin/env bash' '' 'util() {' '  echo hi' '}' >"$repo/lib/util.sh"
  printf '%s\n' '# Notes' '' '#Heading without a space' >"$repo/notes.md"

  cp "$repo/.claude/settings.json" "$repo/settings.json.keep"
  jq '.permissions.deny -= ["Bash(git reset *)", "Bash(git push * -f)", "Bash(git -C * stash *)"]
    | .permissions.allow += ["Bash(*/bin/*)", "Bash"] | .permissions.allow -= ["Bash(bin/*)", "Bash(tests/run)"]
    | del(.hooks.SessionStart, .hooks.PreToolUse)' \
    "$repo/settings.json.keep" >"$repo/.claude/settings.json"
  rm "$repo/settings.json.keep"
  chmod -x "$repo/.claude/hooks/session-start"

  expect_fail "$repo/tests/run"
  grep -q "big.md: 70010 bytes, over the 65536-byte cap" "${LAST_LOG}" || die "size cap not enforced"
  grep -q "probe.py:1: suppression comment" "${LAST_LOG}" || die "suppression ban not enforced"
  for line in 7 8 9 10 11 12 13 14 15 16 17; do
    grep -q "analysis.ipynb:$line: suppression comment" "${LAST_LOG}" || die "a notebook suppression on line $line passed"
  done
  for line in 7 8 9 10 11 12 13 14 15 16 17 18; do
    grep -q "analysis.ipynb:$line: a comment" "${LAST_LOG}" || die "a comment in a notebook's code cell on line $line passed"
  done
  grep -q "analysis.ipynb:3:" "${LAST_LOG}" && die "a notebook's markdown cell was flagged"
  grep -q "analysis.ipynb:19:" "${LAST_LOG}" && die "a notebook's plain code line was flagged"
  for line in 4 6 7 11 19 20 21 22 23 24 25 26 28 29 30 31; do
    grep -q "quiet/test_quiet.py:$line: suppression comment" "${LAST_LOG}" || die "a Python warnings filter on line $line passed"
  done
  for line in 14 15 16 27 32 33 34; do
    grep -q "quiet/test_quiet.py:$line:" "${LAST_LOG}" && die "a warnings filter that raises was flagged on line $line"
  done
  for line in 6 7; do
    grep -q "quiet/quiet.ipynb:$line: suppression comment" "${LAST_LOG}" || die "a notebook warnings filter on line $line passed"
  done
  for line in 6 7 8 9 10 11 12 13 14 17 19 20; do
    grep -q "quiet/test_routes.py:$line: suppression comment" "${LAST_LOG}" ||
      die "a route to the warnings filters on line $line passed"
  done
  for line in 1 2 3 4 5 15 16 18 21 22 23 24; do
    grep -q "quiet/test_routes.py:$line:" "${LAST_LOG}" && die "code that keeps warnings raising was flagged on line $line"
  done
  grep -q "quiet/pytool:3: suppression comment" "${LAST_LOG}" || die "a Python script with no extension escaped the warnings scan"
  for line in 3 10; do
    grep -q "quiet/quiet.ipynb:$line:" "${LAST_LOG}" && die "a notebook line that keeps warnings raising was flagged: $line"
  done
  grep -q "quiet/pyproject.toml:2: sets which warnings pytest raises" "${LAST_LOG}" ||
    die "pytest's filterwarnings setting passed"
  check_bad_configs
  check_guard_branches "$repo"
  check_skips
  check_timeouts
  for msg in "vt/vitest.config.ts:3: leaves tests out of the Vitest run" "vt/vitest.config.ts:4: leaves tests out of the Vitest run" \
    "vt/package.json: the test script narrows which tests node --test runs" \
    "vt2/vitest.shared.ts:1: leaves tests out" "vt2/package.json: the t script" "vt2/package.json: the c script" \
    "vt2/.npmrc:1: node-options narrows" "vt2/node.config.json:1: narrows" "vt3/vitest.config.ts:2: leaves tests out" \
    "vt3/vitest.config.ts:3: leaves tests out"; do
    grep -qF "guards: $msg" "${LAST_LOG}" || die "a runner setting that leaves tests out was not caught: $msg"
  done
  for msg in vt/vitest.config.ts:5 vt/vitest.config.ts:6 vt/vitest.config.ts:8 "vt/package.json: the lint"; do
    grep -qF "guards: $msg" "${LAST_LOG}" && die "a runner setting that keeps every test was flagged: $msg"
  done
  for msg in "test/test_helper.rb: starts SimpleCov without minimum_coverage line: 100, branch: 100" \
    "test/test_helper.rb:4: leaves files out of coverage" \
    "App.xctestplan:1: turns code coverage off" \
    "App.xcodeproj/xcshareddata/xcschemes/App.xcscheme:1: turns code coverage off" \
    "vitest.config.ts:2: counts code coverage never ran as covered"; do
    grep -qF "coverage-config/bad/$msg" "${LAST_LOG}" || die "narrowed coverage was not caught: $msg"
  done
  grep -qF "web/dist/app.js: build or coverage output" "${LAST_LOG}" || die "tracked build output was not caught"
  grep -qF "web/lcov.info: build or coverage output" "${LAST_LOG}" || die "a coverage report was not caught"
  grep -qF "web/app.tsbuildinfo: build or coverage output" "${LAST_LOG}" || die "a TypeScript build info file was not caught"
  grep -qF "rails/vendor/bundle/ruby/gem.rb: build or coverage output" "${LAST_LOG}" || die "an installed gem was not caught"
  grep -qF ".gitignore does not ignore coverage/" "${LAST_LOG}" || die "a missing ignore line was not caught"
  grep -qF "web/bin/ci: a gate script inside an app" "${LAST_LOG}" || die "a gate script inside an app was not caught"
  grep -qF "bin/_root/test: the root app runs from bin/_<language>/" "${LAST_LOG}" || die "a bin/_root script was not caught"
  local missed=""
  for lang in typescript/build rails/build rust/build ios/build javascript/build python/build rust/lint rails/lint ios/lint; do
    grep -qE "bin/_$lang:[0-9]+: installs packages; only bin/dependencies does" "${LAST_LOG}" || missed+=" $lang"
  done
  [ -z "$missed" ] || die "a gate script that installs was not caught:$missed"
  grep -q "bin/_python/dependencies:[0-9]*: installs packages" "${LAST_LOG}" && die "bin/dependencies was refused for installing"
  grep -qF "bin/_typescript/dependencies: installs packages without updating them first" "${LAST_LOG}" ||
    die "a bin/dependencies that only installs was not caught"
  grep -qF "bin/_python/lint: never runs packages_check" "${LAST_LOG}" ||
    die "a gate script that skips packages_check was not caught"
  for plant in a.ts c.tsx b.ts s.sh r.rb p.py t.toml y.yml Package.swift Body.swift lib.rs s.css .gitignore shellcheckrc pytool rbtool shtool \
    zshtool; do
    expected="$(grep -n flagged "$notes/$plant" | cut -d: -f1 | tr '\n' ' ')"
    actual="$(sed -nE "s|^guards: comment-plants/$plant:([0-9]+): a comment.*|\1|p" "${LAST_LOG}" | tr '\n' ' ')"
    assert_eq "$actual" "$expected" "comments found in $plant"
  done
  grep -qF "comment-plants/plain:" "${LAST_LOG}" && die "a file with no shebang was scanned for comments"
  grep -qF "comment-plants/broken.sh: could not be read as bash, so its comments cannot be checked" "${LAST_LOG}" ||
    die "a script the parser cannot read passed the comment scan"
  grep -qF "comment-plants/hashless.sh: could not be read as bash" "${LAST_LOG}" && die "a script with no # was parsed for comments"
  grep -q "long.md: 47 lines (cap 20)" "${LAST_LOG}" || die "rule cap not enforced"
  grep -q "unstamped.md: no audit stamp" "${LAST_LOG}" || die "missing stamp not caught"
  grep -q "probe.md: audit stamp does not match its body" "${LAST_LOG}" || die "stale stamp not caught"
  check_bad_rules
  check_bad_claude
  check_bad_settings
  grep -q "bin/loose: first command is not set -euo pipefail" "${LAST_LOG}" || die "strict mode not enforced"
  grep -qE "^guards: lib/util.sh: " "${LAST_LOG}" && die "a sourced helper at the repo root was held as an entry point"
  grep -q "shfmt would reformat" "${LAST_LOG}" || die "script formatting not enforced"
  grep -qx "+++ bin/messy" "${LAST_LOG}" || die "the shfmt check did not name the unformatted script"
  grep -q "notes.md:3.*MD018" "${LAST_LOG}" || die "markdownlint not enforced"
  grep -q "does not deny Bash(git reset \*)" "${LAST_LOG}" || die "missing deny not caught"
  grep -q "does not deny Bash(git push \* -f)" "${LAST_LOG}" || die "missing force-push deny not caught"
  grep -qxF "guards: .claude/settings.json: does not deny Bash(git -C * stash *)" "${LAST_LOG}" || die "missing git -C deny not caught"
  grep -qxF "guards: .claude/settings.json: does not allow Bash(tests/run)" "${LAST_LOG}" || die "missing tests/run allow not caught"
  grep -qF "allows every command: Bash(*/bin/*)" "${LAST_LOG}" || die "wildcard allow not caught"
  grep -qx "guards: .claude/settings.json: allows every command: Bash" "${LAST_LOG}" || die "bare Bash allow not caught"
  grep -q "no SessionStart hook runs" "${LAST_LOG}" || die "missing hook not caught"

  sed 's/^MAX_AUTHORED_BYTES=65536$/MAX_AUTHORED_BYTES=99999/' "$repo/tests/guards" >"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not pin MAX_AUTHORED_BYTES=65536" "${LAST_LOG}" || die "raised cap not caught"
  sed 's/^MAX_AUTHORED_BYTES=99999$/MAX_AUTHORED_BYTES=65536/' "$repo/tests/guards" >"$repo/tests/guards.raised"
  printf 'MAX_AUTHORED_BYTES=99999\n' >>"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not pin MAX_AUTHORED_BYTES=65536 in its one assignment" "${LAST_LOG}" || die "a second cap assignment was not caught"
  sed '$d' "$repo/tests/guards" >"$repo/tests/guards.raised"
  printf '((MAX_RULE_LINES += 10))\n' >>"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not pin MAX_RULE_LINES=20 in its one assignment" "${LAST_LOG}" || die "an arithmetic cap assignment was not caught"
  local raise
  for raise in '((MAX_RULE_LINES <<= 1))' '((MAX_CLAUDE_LINES |= 4096))' 'printf -v MAX_RULE_CHARS %s 99999'; do
    sed '$d' "$repo/tests/guards" >"$repo/tests/guards.raised"
    printf '%s\n' "$raise" >>"$repo/tests/guards.raised"
    mv "$repo/tests/guards.raised" "$repo/tests/guards"
    chmod +x "$repo/tests/guards"
    expect_fail "$repo/tests/run"
    grep -q "in its one assignment" "${LAST_LOG}" || die "a cap raised another way was not caught: $raise"
  done
  sed -e "s/RULE_LINES=\"\\\$MAX_RULE_LINES\"/RULE_LINES=\"\$((MAX_RULE_LINES * 10))\"/" "$repo/tests/guards" >"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not hand every rule and CLAUDE.md cap to its scan" "${LAST_LOG}" || die "a rule cap hand-off edit was not caught"
  sed -e "\$d" -e "s/RULE_LINES=\"\\\$((MAX_RULE_LINES \\* 10))\"/RULE_LINES=\"\\\$MAX_RULE_LINES\"/" \
    -e "s/^    BACKWARD=/    RULE_LINES=999 BACKWARD=/" "$repo/tests/guards" >"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not fail .claude/rules/long.md: 21 lines (cap 20)" "${LAST_LOG}" || die "a cap overridden past its hand-off was not caught"
  sed -e "s/^    RULE_LINES=999 BACKWARD=/    BACKWARD=/" "$repo/tests/guards" >"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  sed -e "s/CAP=\"\\\$MAX_AUTHORED_BYTES\"/CAP=999999/" "$repo/tests/guards" >"$repo/tests/guards.raised"
  mv "$repo/tests/guards.raised" "$repo/tests/guards"
  chmod +x "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not hold every file to MAX_AUTHORED_BYTES" "${LAST_LOG}" || die "a byte cap kept from its scan was not caught"
}

copies_findings() {
  local bin="$1" lang script
  for lang in ios rails typescript javascript python rust shell; do
    for script in ci format lint build test dependencies; do
      [ -x "$bin/_$lang/$script" ] || echo "$lang bin/$script is not executable"
    done
    grep -q '^finish_steps || ' "$bin/_$lang/ci" || echo "$lang ci does not run its steps through bin/lib/steps.sh"
  done
  for lang in typescript javascript rails; do
    [ -x "$bin/_$lang/open" ] || echo "$lang bin/open is not executable"
    [ -x "$bin/_$lang/qa" ] || echo "$lang bin/qa is not executable"
  done
  for lang in typescript javascript python rails; do
    grep -q '/lib/sources\.sh"$' "$bin/_$lang/test" || echo "$lang test does not source lib/sources.sh"
    ! grep -q '^is_source() {' "$bin/_$lang/test" || echo "$lang test keeps its own is_source"
  done
}

test_copies_match() {
  say "every language ships its scripts"
  local found want plant="$WORK/bin"
  found="$(copies_findings "$BIN_STUBS/bin")"
  [ -z "$found" ] || die "$found"
  copy_dir "$BIN_STUBS/bin" "$plant"
  chmod -x "$plant/_rust/lint" "$plant/_rails/qa" "$plant/_typescript/open"
  grep -v '^finish_steps || ' "$BIN_STUBS/bin/_shell/ci" >"$plant/_shell/ci"
  grep -v '/lib/sources\.sh"$' "$BIN_STUBS/bin/_python/test" >"$plant/_python/test"
  want=$(printf '%s\n' "rust bin/lint is not executable" "shell ci does not run its steps through bin/lib/steps.sh" \
    "typescript bin/open is not executable" "rails bin/qa is not executable" \
    "python test does not source lib/sources.sh")
  assert_eq "$(copies_findings "$plant")" "$want" "planted copies"
}

test_stamp_rules_failed_write() {
  say "bin/stamp-rules leaves no temp file behind when its write fails"
  local dir="$WORK/failed-writes" tmp="$WORK/failed-writes-tmp"
  mkdir -p "$dir" "$tmp"
  printf '# Locked\n\nA rule.\n' >"$dir/locked.md"
  chmod 444 "$dir/locked.md"
  in_run "$tmp" run_log "$BIN_STUBS/bin/stamp-rules" "$dir/locked.md"
  [ "$LAST_RC" -ne 0 ] || die "bin/stamp-rules passed a rule it could not write"
  [ -z "$(find "$tmp" -mindepth 1)" ] || die "bin/stamp-rules left temp files: $(find "$tmp" -mindepth 1 | tr '\n' ' ')"
}

test_ci_timeout_failed_write() {
  say "bin/_ci-timeout leaves no temp file behind when its write fails"
  local dir="$WORK/failed-writes" tmp="$WORK/failed-writes-tmp"
  mkdir -p "$dir" "$tmp"
  printf 'host 1 5\n' >"$dir/.ci-timeout"
  chmod 444 "$dir/.ci-timeout"
  in_run "$tmp" run_log "$BIN_STUBS/bin/_ci-timeout" app "$dir/.ci-timeout" 5 1
  [ "$LAST_RC" -ne 0 ] || die "bin/_ci-timeout passed a time file it could not write"
  [ -z "$(find "$tmp" -mindepth 1)" ] || die "bin/_ci-timeout left temp files: $(find "$tmp" -mindepth 1 | tr '\n' ' ')"
}

test_changed_empty() {
  say "bin/ci --changed on a clean tree"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$BIN_STUBS/bin" "$repo/bin"
  git -C "$repo" add bin
  git -C "$repo" commit -q -m "bin"
  expect_ok "$repo/bin/ci" --changed
  grep -q "nothing dirty" "${LAST_LOG}" || die "missing nothing-dirty line"
  mkdir -p "$repo/app"
  printf 'host 5\n' >"$repo/app/.ci-timeout"
  printf 'host 5\n' >"$repo/.ci-timeout"
  expect_ok "$repo/bin/ci" --changed
  grep -q "nothing dirty" "${LAST_LOG}" || die "bin/ci --changed counted a .ci-timeout as a change"
  run_log "$repo/bin/lint"
  assert_rc 1 "bin/lint with no app"
  grep -qx "bin/lint: no app or suite to run" "${LAST_LOG}" || die "bin/lint ran with no app or suite"
}

test_suite_run() {
  say "tests/run holds kit scripts to bash and the temp helper and runs the guards"
  local repo log left
  repo="$(new_repo)"
  keep "$repo"
  log="$repo/guards.log"
  mkdir -p "$repo/tests" "$repo/test/lib" "$repo/starter/tests" "$repo/bin/lib"
  cp "$BIN_STUBS/tests/run" "$repo/tests/run"
  cp "$HERE/lib/harness.sh" "$repo/test/lib/harness.sh"
  cp "$BIN_STUBS/bin/lib/tmp.sh" "$repo/bin/lib/tmp.sh"
  printf '%s\n' '#!/usr/bin/env bash' "echo guards >>\"\$(dirname \"\$0\")/../../guards.log\"" >"$repo/starter/tests/run"
  chmod +x "$repo/starter/tests/run"
  echo "one" >"$repo/bin/tool"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "suite"
  expect_ok "$repo/tests/run"
  assert_eq "$(cat "$log")" "guards" "the guards tests/run runs"
  mkdir -p "$WORK/git-all"
  cat >"$WORK/git-all/git" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  [ "\$arg" != ls-files ] || exit 128
done
exec "$(command -v git)" "\$@"
EOF
  chmod +x "$WORK/git-all/git"
  : >"$log"
  expect_fail env PATH="$WORK/git-all:$PATH" "$repo/tests/run"
  grep -q "tests/run: git could not list the repo's files" "${LAST_LOG}" || die "tests/run passed a repo listing that failed"
  [ ! -s "$log" ] || die "tests/run ran the guards after git could not list the repo's files"
  printf '#!/bin/sh\necho posix\n' >"$repo/bin/posix"
  expect_fail "$repo/tests/run"
  grep -qF "bin/posix: shebang is #!/bin/sh" "${LAST_LOG}" || die "tests/run passed a kit script that is not bash"
  rm "$repo/bin/posix"
  local maker=mktemp form
  for form in "\$($maker)" "\$($maker -t probe)" "\$( $maker -q )" "\`$maker -d\`"; do
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "log=\"$form\"" "rm -rf \"\$log\"" >"$repo/test/scratch"
    expect_fail "$repo/tests/run"
    grep -qF "test/scratch:3: a temp file made with no template lands outside the run folder on macOS" "${LAST_LOG}" ||
      die "tests/run passed a test script whose temp file has no template: $form"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "log=\"\$($maker -t probe.XXXXXX)\"" "rm -f \"\$log\"" \
    >"$repo/test/scratch"
  expect_ok "$repo/tests/run"
  rm "$repo/test/scratch"
  for form in "log=\"\$($maker -t probe.XXXXXX)\"" "log=\"\${TMPDIR:-.}/probe\"" "log=/tmp/probe" "log=\"/private/tmp/probe\"" \
    "trap 'rm -f probe' EXIT"; do
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "$form" >"$repo/bin/scratch"
    expect_fail "$repo/tests/run"
    grep -qF "bin/scratch:3: handles a temp file itself; take temp files and exit work from bin/lib/tmp.sh" "${LAST_LOG}" ||
      die "tests/run passed a kit script that handles a temp file itself: $form"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\$0\")/lib/tmp.sh\"" "log=\"\$(tmp_file probe)\"" \
    "cache=\"\$PWD/tmp/cache\"" "trap 'exit 130' INT TERM" "echo \"\$log \$cache\"" >"$repo/bin/scratch"
  expect_ok "$repo/tests/run"
  rm "$repo/bin/scratch"
  in_run "$WORK/parts-tmp" expect_ok env -u NODE_COMPILE_CACHE "$repo/tests/run" --force
  left="$(left_in "$WORK/parts-tmp")"
  [ -z "$left" ] || die "tests/run left temp files: $left"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/harness.sh\"" 'start_work' \
    "mktemp \"\${TMPDIR:?}/tool.XXXXXX\" >/dev/null" >"$WORK/leaves-tmp"
  chmod +x "$WORK/leaves-tmp"
  in_run "$WORK/work-tmp" expect_ok "$WORK/leaves-tmp"
  [ -z "$(left_in "$WORK/work-tmp")" ] || die "a test's tool left temp files: $(left_in "$WORK/work-tmp")"
  in_run "$WORK/parts-tmp" expect_ok env -u NODE_COMPILE_CACHE /bin/bash "$repo/tests/run" --force
  left="$(left_in "$WORK/parts-tmp")"
  [ -z "$left" ] || die "tests/run under /bin/bash left temp files: $left"
}

rust_offline() {
  local script="$1" stubs="$WORK/offline-cargo" app="$WORK/offline-app"
  say "Rust's bin/$script never reaches the network"
  mkdir -p "$stubs" "$app"
  cat >"$stubs/cargo" <<'EOF'
#!/usr/bin/env bash
printf 'CARGO_NET_OFFLINE=%s\n' "${CARGO_NET_OFFLINE:-}"
EOF
  chmod +x "$stubs/cargo"
  run_log env -u CARGO_NET_OFFLINE PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rust/$script"
  grep -qx "CARGO_NET_OFFLINE=true" "${LAST_LOG}" || die "Rust bin/$script let cargo reach the network"
  ! grep -qx "CARGO_NET_OFFLINE=" "${LAST_LOG}" || die "Rust bin/$script ran cargo online"
}

test_rust_offline_build() { rust_offline build; }
test_rust_offline_lint() { rust_offline lint; }
test_rust_offline_test() { rust_offline test; }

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
    -p core --manifest-path core/Cargo.toml --target-dir core core -- --skip core
  grep -qxF "TOOL args=[llvm-cov --workspace --fail-under-lines 100 -p core --manifest-path core/Cargo.toml --target-dir core -- --skip core]" \
    "${LAST_LOG}" || die "Rust bin/test dropped an option's value that names a path, or kept a named path"
  run_log env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$BIN_STUBS/bin/_ios/test" \
    --scratch-path scratch -Xswiftc scratch --build-path scratch scratch
  grep -qF "TOOL args=[test --disable-automatic-resolution --enable-code-coverage -Xswiftc -warnings-as-errors -Xcc -Werror --scratch-path scratch -Xswiftc scratch --build-path scratch]" \
    "${LAST_LOG}" || die "iOS bin/test dropped an option's value that names a path, or kept a named path"
  return 0
}

test_rust_dependencies_no_install() {
  say "Rust's bin/dependencies never lets rustup install a toolchain"
  local stubs="$WORK/no-install" app="$WORK/no-install-app"
  mkdir -p "$stubs" "$app"
  cat >"$stubs/cargo" <<'EOF'
#!/usr/bin/env bash
printf 'RUSTUP_AUTO_INSTALL=%s\n' "${RUSTUP_AUTO_INSTALL:-}"
EOF
  chmod +x "$stubs/cargo"
  run_log env -u RUSTUP_AUTO_INSTALL PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rust/dependencies"
  assert_rc 0 "Rust dependencies with a stand-in cargo"
  grep -qx "RUSTUP_AUTO_INSTALL=0" "${LAST_LOG}" || die "Rust bin/dependencies let rustup install a toolchain"
}

test_rust_toolchain_no_install() {
  say "the Rust scripts' toolchain setup never lets rustup install a toolchain"
  (
    unset RUSTUP_AUTO_INSTALL
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_rust/lib/toolchain.sh"
    [ "${RUSTUP_AUTO_INSTALL:-}" = 0 ]
  ) || die "the Rust scripts let rustup install a toolchain"
}

test_python_dependencies_no_install() {
  say "Python's bin/dependencies never lets uv download a Python"
  local stubs="$WORK/no-install" app="$WORK/no-install-app"
  mkdir -p "$stubs" "$app"
  cat >"$stubs/uv" <<'EOF'
#!/usr/bin/env bash
printf 'uv %s UV_PYTHON_DOWNLOADS=%s\n' "$*" "${UV_PYTHON_DOWNLOADS:-}"
[ "$1 $2" != "python find" ] || exit 1
EOF
  chmod +x "$stubs/uv"
  printf '3.99\n' >"$app/.python-version"
  run_log env -u CI -u UV_PYTHON_DOWNLOADS HOME="$app" PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  assert_rc 1 "Python dependencies with no Python that matches the pin"
  grep -q "no installed Python matches .python-version (3.99)" "${LAST_LOG}" ||
    die "Python bin/dependencies ran without the pinned Python"
  grep -q "^uv sync" "${LAST_LOG}" && die "Python bin/dependencies synced before checking the pinned Python"
  run_log env CI=1 HOME="$app" PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  assert_rc 0 "Python dependencies in CI with a stand-in uv"
  grep -q "^uv sync .* UV_PYTHON_DOWNLOADS=never$" "${LAST_LOG}" || die "Python bin/dependencies let uv download a Python"
}

test_python_toolchain() {
  say "the Python scripts' toolchain setup never lets uv download a Python and takes every pin form"
  local stubs="$WORK/pins" app="$WORK/pins-app" pin
  mkdir -p "$stubs" "$app"
  (
    unset UV_PYTHON_DOWNLOADS
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_python/lib/toolchain.sh"
    [ "${UV_PYTHON_DOWNLOADS:-}" = never ]
  ) || die "the Python scripts let uv download a Python"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "Python 3.13.12"' >"$stubs/python3.13"
  printf '%s\n' '#!/usr/bin/env bash' "echo \"$stubs/python3.13\"" >"$stubs/uv"
  chmod +x "$stubs/python3.13" "$stubs/uv"
  for pin in 3.13 3.13.12 cpython@3.13 3.13t cpython-3.13.12-macos-aarch64-none pypy '>=3.12' 3.12 cpython@3.14; do
    printf '%s\n' "$pin" >"$app/.python-version"
    if (
      # shellcheck source=/dev/null
      . "$BIN_STUBS/bin/_python/lib/toolchain.sh"
      PATH="$stubs:$PATH" toolchain_check "$app"
    ) >/dev/null 2>&1; then
      case "$pin" in
        3.12 | cpython@3.14) die "the Python toolchain check passed Python 3.13.12 for the pin $pin" ;;
      esac
    else
      case "$pin" in
        3.12 | cpython@3.14) ;;
        *) die "the Python toolchain check failed the pin $pin, which Python 3.13.12 meets" ;;
      esac
    fi
  done
}

calls_stub() {
  printf '%s\n' '#!/usr/bin/env bash' "printf '$2 %s\\n' \"\$*\" >>\"$3\"" >"$1/$2"
  chmod +x "$1/$2"
}

test_python_dependencies_once() {
  say "Python's bin/dependencies never re-checks what its update just installed"
  local stubs="$WORK/deps-once" app="$WORK/deps-once-app" calls="$WORK/deps-once-calls"
  mkdir -p "$stubs" "$app"
  calls_stub "$stubs" uv "$calls"
  : >"$calls"
  expect_ok env CI=1 HOME="$app" PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_python/dependencies"
  assert_eq "$(cat "$calls")" "uv sync --upgrade --compile-bytecode" "the tools Python bin/dependencies ran"
}

test_rails_dependencies_once() {
  say "Rails' bin/dependencies never re-checks what its update just installed"
  local stubs="$WORK/deps-once" app="$WORK/deps-once-app" calls="$WORK/deps-once-calls"
  mkdir -p "$stubs" "$app"
  calls_stub "$stubs" bundle "$calls"
  : >"$calls"
  expect_ok env PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rails/dependencies"
  assert_eq "$(sort "$calls" | tr '\n' ';')" \
    "bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error;bundle exec bundler-audit check --update;bundle update --all;" \
    "the tools Rails bin/dependencies ran"
}

checked_once() {
  local lang="$1" app="$WORK/no-app"
  say "$lang's steps skip the toolchain and package checks its bin/ci ran"
  mkdir -p "$app"
  printf '%s\n' '.package(url: "https://example.com/dep.git", from: "1.0.0")' >"$app/Package.swift"
  (
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_$lang/lib/toolchain.sh"
    FLOW_CHECKED_APP="$app" PATH=/nonexistent toolchain_check "$app" &&
      FLOW_CHECKED_APP="$app" PATH=/nonexistent packages_check "$app"
  ) || die "$lang ran a check its bin/ci already ran"
  if (
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_$lang/lib/toolchain.sh"
    toolchain_check "$app"
  ) 2>/dev/null; then
    die "$lang skipped a toolchain check nothing ran"
  fi
  if (
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_$lang/lib/toolchain.sh"
    packages_check "$app"
  ) 2>/dev/null; then
    die "$lang skipped a package check nothing ran"
  fi
  grep -qxF "export FLOW_CHECKED_APP=\"\$root\"" "$BIN_STUBS/bin/_$lang/ci" || die "$lang ci does not pass its checks to its steps"
}

test_typescript_checked_once() { checked_once typescript; }
test_javascript_checked_once() { checked_once javascript; }
test_python_checked_once() { checked_once python; }
test_rails_checked_once() { checked_once rails; }
test_rust_checked_once() { checked_once rust; }
test_ios_checked_once() { checked_once ios; }
