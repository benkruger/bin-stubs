#!/usr/bin/env bash

SURVEY_NEEDS=(shellcheck shfmt markdownlint-cli2 rg claude node npm uv ruby bundle cargo rustc cargo-llvm-cov
  cargo-audit xcodebuild xcrun swift)

survey_stubs() {
  local tool
  SURVEY_STUBS="$WORK/survey-tools"
  mkdir -p "$SURVEY_STUBS"
  for tool in "${SURVEY_NEEDS[@]}"; do
    printf '%s\n' '#!/usr/bin/env bash' >"$SURVEY_STUBS/$tool"
    chmod +x "$SURVEY_STUBS/$tool"
  done
  for tool in git perl jq; do
    ln -s "$(command -v "$tool")" "$SURVEY_STUBS/$tool"
  done
}

survey() {
  run_log env PATH="$PATH:$SURVEY_STUBS" "$BIN_STUBS/bin/survey" "$@"
}

survey_without() {
  local tool="$1" dirs dir path=""
  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    [ -x "$dir/$tool" ] || path+="${path:+:}$dir"
  done
  mv "$SURVEY_STUBS/$tool" "$WORK/hidden-tool"
  run_log env PATH="$path:$SURVEY_STUBS" "$BIN_STUBS/bin/survey" "$2"
  mv "$WORK/hidden-tool" "$SURVEY_STUBS/$tool"
}

survey_part() {
  awk -v title="## $1" '$0 == title { on = 1; next } /^## / { on = 0 } on && NF' "${LAST_LOG}"
}

survey_put() {
  local repo="$1" path
  shift
  for path in "$@"; do
    mkdir -p "$repo/$(dirname "$path")"
    : >"$repo/$path"
  done
}

survey_save() {
  git -C "$1" add -A
  git -C "$1" commit -q -m shape
}

survey_rows() {
  awk -F '\t' -v wanted=" every $* " 'NR > 1 && index(wanted, " " $3 " ")' "$LISTED" | wc -l | tr -d ' '
}

test_survey_repo() {
  say "survey names the branch, the last prime and what stops a prime, and writes nothing"
  local repo rows ours origin="$WORK/survey-origin.git" tree="$WORK/survey-tree" before
  survey_stubs
  repo="$(new_repo)"
  keep "$repo"
  rows="$(survey_rows shell)"
  touch -t 202001010000 "$repo/.gitignore"
  before="$(cd "$repo" && find . | LC_ALL=C sort && shasum -a 256 .git/index)"

  survey "$repo"
  assert_rc 0 "bin/survey on a repo holding nothing"
  ours="$(sed -n "s/^\\.claude\\/rules: 0 rules, 0 characters read at the start; with bin-stubs's \\([0-9]*\\) that is .*/\\1/p" "${LAST_LOG}")"
  [ "${ours:-0}" -gt 0 ] || die "the survey counted no characters in the rules bin-stubs ships"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' \
    "## repo" "branch: main" "upstream: none" "primed: never" "" \
    "## apps" "none" "" \
    "## manifests bin/ci would not run" "none" "" \
    "## files an app's scripts do not use" "none" "" \
    "## taken paths" "files: $rows to copy, 0 to update, 0 as shipped" "" \
    "## agent files" "CLAUDE.md: none" ".claude/settings.json: none" \
    ".claude/rules: 0 rules, 0 characters read at the start; with bin-stubs's $ours that is $ours of 12000" "" \
    "## git" "core.hooksPath: not set" "" \
    "## text files over 65536 bytes" "none" "" \
    "## tools this computer lacks" "none")" "the survey of a repo holding nothing"
  assert_eq "$(cd "$repo" && find . | LC_ALL=C sort && shasum -a 256 .git/index)" "$before" "the repo after its survey"
  assert_eq "$(git -C "$repo" status --porcelain)" "" "what the survey changed"

  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main
  git -C "$repo" switch -q -c topic
  printf 'notes\n' >"$repo/notes.txt"
  survey "$repo"
  assert_eq "$(survey_part repo)" "$(printf '%s\n' "branch: topic" "upstream: origin/main" "primed: never" \
    "stop the branch is topic; prime from main" \
    "stop uncommitted changes: 1; commit or remove them first")" "a repo on another branch with a file not committed"
  rm "$repo/notes.txt"
  git -C "$repo" switch -q --detach
  survey "$repo"
  assert_eq "$(survey_part repo)" "$(printf '%s\n' "branch: none" "upstream: origin/main" "primed: never" \
    "stop no branch is checked out; prime from main")" "a repo with no branch checked out"
  git -C "$repo" switch -q main

  mkdir "$repo/tests"
  printf 'bin-stubs today\n' >"$repo/tests/copy-list"
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part repo | sed -n 3p)" "primed: tests/copy-list names no bin-stubs commit" "a list bin-stubs did not write"

  run_log "$BIN_STUBS/bin/survey"
  assert_rc 2 "bin/survey with no repo"
  assert_eq "$(cat "${LAST_LOG}")" "usage: bin/survey <repo>" "what it printed"
  run_log "$BIN_STUBS/bin/survey" "$repo/tests"
  assert_rc 2 "bin/survey on a folder inside a repo"
  assert_eq "$(cat "${LAST_LOG}")" "bin/survey: $repo/tests is not the root of a git repo" "what it printed"

  mkdir -p "$tree/bin/_python" "$tree/bin/_cobol"
  cp "$BIN_STUBS/bin/survey" "$tree/bin/survey"
  run_log "$tree/bin/survey" "$repo"
  assert_rc 1 "bin/survey beside a language it lists no tools for"
  assert_eq "$(cat "${LAST_LOG}")" "bin/survey: no tools listed for cobol" "what it printed"
}

test_survey_apps() {
  say "survey names each app bin/ci would run, each manifest it would not and each file an app's scripts do not use"
  local repo
  survey_stubs
  repo="$(new_repo)"
  keep "$repo"
  survey_put "$repo" pyproject.toml poetry.lock .flake8 package.json \
    web/package.json web/bun.lock web/vitest.config.js web/eslint.config.js \
    web/packages/ui/package.json web/packages/ui/package-lock.json web/packages/ui/pyproject.toml \
    api/package.json api/tsconfig.json api/jest.config.ts api/biome.json \
    ios/App.xcodeproj/project.pbxproj ios/App.xcodeproj/project.xcworkspace/contents.xcworkspacedata \
    ios/Podfile ios/Local/Package.swift ios/Pods/Pods.xcodeproj/project.pbxproj \
    core/Cargo.toml core/.config/nextest.toml site/Gemfile site/.rspec site/.standard.yml tool/test/run \
    services/api/pyproject.toml legacy/setup.py go/go.mod net/App.csproj android/build.gradle jobs/package.json \
    board/vitest.config.js board/eslint.config.js board/biome.json board/yarn.lock
  printf '{ "dependencies": { "svelte": "5.0.0" } }\n' >"$repo/board/package.json"
  chmod +x "$repo/tool/test/run"
  survey_save "$repo"

  survey "$repo"
  assert_rc 0 "bin/survey on a repo of nine apps"
  assert_eq "$(survey_part apps)" "$(printf '%s\n' "root: python" "api: typescript" "board: svelte" "core: rust" "ios: ios" \
    "jobs: javascript" "stop jobs: bin/ci keeps that name for itself; rename the folder" \
    "site: rails" "tool: shell" "web: javascript")" "the apps"
  assert_eq "$(survey_part "manifests bin/ci would not run")" "$(printf '%s\n' \
    "stop android/build.gradle: a Java or Kotlin app, and bin-stubs has no scripts for Java or Kotlin" \
    "stop go/go.mod: a Go app, and bin-stubs has no scripts for Go" \
    "ios/Local/Package.swift: inside the ios app" \
    "stop legacy/setup.py: a Python app with no pyproject.toml, which is how bin/ci finds one" \
    "stop net/App.csproj: a .NET app, and bin-stubs has no scripts for .NET" \
    "services/api/pyproject.toml: inside the root app" \
    "web/packages/ui/package.json: inside the web app, with its own package-lock.json" \
    "web/packages/ui/pyproject.toml: inside the web app")" "the manifests no app owns"
  assert_eq "$(survey_part "files an app's scripts do not use")" "$(printf '%s\n' \
    "root: .flake8: a config the python scripts do not read" \
    "root: package.json: a manifest the python scripts do not read" \
    "stop root: poetry.lock: a package manager the python scripts do not use" \
    "api: biome.json: a config the typescript scripts do not read" \
    "stop api: jest.config.ts: a test tool the typescript scripts do not use" \
    "board: biome.json: a config the svelte scripts do not read" \
    "stop board: yarn.lock: a package manager the svelte scripts do not use" \
    "stop core: .config/nextest.toml: a test tool the rust scripts do not use" \
    "stop ios: Podfile: a package manager the ios scripts do not use" \
    "stop site: .rspec: a test tool the rails scripts do not use" \
    "site: .standard.yml: a config the rails scripts do not read" \
    "stop web: bun.lock: a package manager the javascript scripts do not use" \
    "web: eslint.config.js: a config the javascript scripts do not read" \
    "stop web: vitest.config.js: a test tool the javascript scripts do not use")" "the files its scripts leave unused"
  assert_eq "$(survey_part "taken paths")" "files: $(sed 1d "$LISTED" | wc -l | tr -d ' ') to copy, 0 to update, 0 as shipped" \
    "the files a repo of every language gets"
  assert_eq "$(survey_part "tools this computer lacks")" "none" "the tools a computer holding every one lacks"
  survey_without uv "$repo"
  assert_eq "$(survey_part "tools this computer lacks")" "uv: not installed; a python app needs it" "a computer with no uv"
  survey_without claude "$repo"
  assert_eq "$(survey_part "tools this computer lacks")" "claude: not installed; every repo needs it" "a computer with no claude"

  repo="$(new_repo)"
  survey_put "$repo" services/api/pyproject.toml tests/package.json
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part apps)" "none" "the apps of a repo whose manifests sit too deep"
  survey_put "$repo" site/svelte.config.js
  printf '{ "devDependencies": { "@sveltejs/kit": "2", "svelte": "5" } }\n' >"$repo/site/package.json"
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part apps)" "$(printf '%s\n' "site: svelte" \
    "stop site: a SvelteKit app, and bin-stubs has no scripts for SvelteKit")" "the apps of a repo holding a SvelteKit app"
  assert_eq "$(survey_part "manifests bin/ci would not run")" "$(printf '%s\n' \
    "stop services/api/pyproject.toml: no app above it, so bin/ci never runs it" \
    "stop tests/package.json: no app above it, so bin/ci never runs it")" "manifests with no app above them"

  repo="$(new_repo)"
  survey_put "$repo" app.py requirements.txt native/main.c native/more.c bin/lib/own.pl docs/conf.py
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part "manifests bin/ci would not run")" "$(printf '%s\n' \
    "stop 2 C files, as native/main.c: bin/ci finds no app here to check that code in" \
    "stop 1 Python file, as app.py: bin/ci finds no app here to check that code in")" "source code with no app"
  mkdir -p "$repo/api" "$repo/old" "$repo/plain" "$repo/web"
  printf '{ "packageManager": "pnpm@9.12.0" }\n' >"$repo/package.json"
  printf '{ "packageManager": "npm@11.0.0", "scripts": { "test": "npm run test:unit", "test:unit": "jest" } }\n' | tee "$repo/plain/package.json" >"$repo/web/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  : >"$repo/jest.config.js"
  printf '[tool.poetry]\nname = "old"\n' >"$repo/old/pyproject.toml"
  printf '[project]\nname = "api"\n\n[tool.poetry]\n' >"$repo/api/pyproject.toml"
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part "manifests bin/ci would not run")" "$(printf '%s\n' \
    "package.json: holds settings and packages for the apps below it, and is not an app itself" \
    "2 C files, as native/main.c: in no app, so only the guards read that code" \
    "1 JavaScript file, as jest.config.js: in no app, so only the guards read that code" \
    "1 Python file, as app.py: in no app, so only the guards read that code")" "source code beside the apps"
  assert_eq "$(survey_part "files an app's scripts do not use")" "$(printf '%s\n' \
    "stop old: pyproject.toml: is set up for poetry alone, a package manager the python scripts do not use" \
    "stop web: package.json: sets up Jest, a test tool the typescript scripts do not use" \
    "stop root: package.json: names pnpm, a package manager the typescript scripts do not use" \
    "stop root: jest.config.js: a test tool the typescript scripts do not use")" "tools only a manifest names"
}

test_survey_taken() {
  say "survey names each path of bin-stubs's a repo has taken, and what an update would replace or drop"
  local repo rows sum tab
  tab="$(printf '\t')"
  survey_stubs
  repo="$(new_repo)"
  keep "$repo"
  survey_put "$repo" bin/ci bin/deploy bin/_root/ci web/package.json web/bin/test checks/links checks/.keep Tests/AppTests/A.swift
  printf 'own\n' >"$repo/bin/ci"
  printf 'settings.json\n!.claude/settings.json\n.claude/hooks/\n' >>"$repo/.gitignore"
  survey_save "$repo"
  rows="$(survey_rows javascript)"
  survey "$repo"
  assert_eq "$(survey_part "taken paths")" "$(printf '%s\n' "files: $((rows - 1)) to copy, 0 to update, 0 as shipped" \
    "Tests: on a disk that ignores case, git saves bin-stubs's tests/ files under this folder" \
    "bin/_root/ci: bin/_<language>/ holds only bin-stubs's files" \
    "bin/ci: differs from the file bin-stubs ships" \
    "checks/links: bin/ci runs every file in checks/ as a dated check" \
    "web/bin/test: a gate script inside an app; the root bin/ runs every app" \
    "stop .gitignore:$(wc -l <"$repo/.gitignore" | tr -d ' '): .claude/hooks/ keeps $(awk -F '\t' '$4 ~ /^\.claude\/hooks\//' "$LISTED" | wc -l | tr -d ' ') of the files bin-stubs adds out of git, as .claude/hooks/lib/git.pl; narrow that line")" "a repo with its own gate"

  repo="$(new_repo)"
  survey_put "$repo" test/run checks/pin
  chmod +x "$repo/test/run"
  copy_listed "$repo" . shell
  survey_save "$repo"
  rows="$(survey_rows shell)"
  survey "$repo"
  assert_eq "$(survey_part repo | sed -n 3p)" "primed: $(sed -n 1p "$LISTED")" "the prime a repo's list names"
  assert_eq "$(survey_part "taken paths")" "files: 0 to copy, 0 to update, $rows as shipped" "a repo holding every file as shipped"

  printf 'echo changed\n' >>"$repo/bin/ci"
  survey_put "$repo" bin/_shell/extra
  printf 'old\t-\tevery\tbin/old-script\tbin/old-script\n' >>"$repo/tests/copy-list"
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part "taken paths")" "$(printf '%s\n' "files: 0 to copy, 0 to update, $((rows - 1)) as shipped" \
    "bin/_shell/extra: bin/_<language>/ holds only bin-stubs's files" \
    "bin/ci: differs from the file bin-stubs ships" \
    "bin/old-script: in tests/copy-list, and bin-stubs ships it no more")" "a primed repo with a changed, a stray and a dropped file"

  sum="$(shasum -a 256 "$repo/bin/ci")"
  awk -F '\t' -v sum="${sum%% *}" 'BEGIN { OFS = FS } $4 == "bin/ci" { $1 = sum } { print }' "$repo/tests/copy-list" >"$WORK/older-list"
  cp "$WORK/older-list" "$repo/tests/copy-list"
  grep -q "^${sum%% *}${tab}x${tab}every${tab}bin/ci${tab}" "$repo/tests/copy-list" || die "the test did not write an older list"
  survey_save "$repo"
  survey "$repo"
  assert_eq "$(survey_part "taken paths" | sed -n 1p)" "files: 0 to copy, 1 to update, $((rows - 1)) as shipped" \
    "a file the repo holds as an older bin-stubs shipped it"
}

test_survey_agents() {
  say "survey names a repo's agent files, hooks, CI and big files, and each rule the guards would fail"
  local repo ours total line
  survey_stubs
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/.claude/rules/data" "$repo/.claude/hooks" "$repo/.grok/rules" "$repo/.husky" "$repo/hooks" \
    "$repo/.github/workflows" "$repo/data" "$repo/web"
  printf '# Project\n\nRead .claude/rules first.\n' >"$repo/CLAUDE.md"
  printf '# Agents é\n' >"$repo/AGENTS.md"
  printf '%s\n' '{"permissions":{"allow":["Bash(ls)"]},"hooks":{"Stop":[]}}' >"$repo/.claude/settings.json"
  printf '# Own\n\nA rule.\n' >"$repo/.claude/rules/own.md"
  printf '# Nested\n\nA rule.\n' >"$repo/.claude/rules/data/nested.md"
  printf '# Theirs\n\nA rule.\n' >"$repo/.claude/rules/work-loop.md"
  printf '%s\n' '---' 'paths:' '  - "**/*.py"' '---' '# Scoped' '' 'A rule.' >"$repo/.claude/rules/scoped.md"
  {
    printf '# Long\n\n'
    for line in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
      printf 'line\n'
    done
  } >"$repo/.claude/rules/long.md"
  survey_put "$repo" .claude/hooks/guard .grok/rules/a.md .husky/pre-commit hooks/pre-push hooks/useThing.js \
    .pre-commit-config.yaml .github/workflows/ci.yml .gitlab-ci.yml
  head -c 70000 /dev/zero | tr '\0' 'a' >"$repo/data/structure.sql"
  cp "$repo/data/structure.sql" "$repo/data/made.sql"
  cp "$repo/data/structure.sql" "$repo/web/package-lock.json"
  head -c 70000 /dev/zero >"$repo/data/blob.bin"
  printf 'data/made.sql linguist-generated\n' >>"$repo/.gitattributes"
  survey_save "$repo"
  git -C "$repo" config core.hooksPath .husky

  survey "$repo"
  assert_rc 0 "bin/survey on a repo with agent files"
  line="$(survey_part "agent files" | sed -n 6p)"
  ours="$(sed -n "s/^\\.claude\\/rules: 4 rules, 141 characters read at the start; with bin-stubs's \\([0-9]*\\) that is [0-9]* of 12000\$/\\1/p" <<<"$line")"
  total="${line##* that is }"
  [ -n "$ours" ] || die "the survey did not count the repo's own rules: $line"
  assert_eq "${total%% *}" "$((ours + 141))" "the characters read at the start once bin-stubs's rules arrive"
  assert_eq "$(survey_part "agent files" | sed 6d)" "$(printf '%s\n' \
    "CLAUDE.md: 3 lines, 37 characters" "AGENTS.md: 1 line, 11 characters" \
    ".claude/settings.json: 1 allow, 0 deny, hooks on Stop" ".claude/hooks: 1 file" ".grok: 1 file" \
    ".claude/rules: 4 rules bin/commit has not reviewed" \
    ".claude/rules/data/nested.md: nested in a folder inside .claude/rules; move it up into .claude/rules" \
    ".claude/rules/long.md: 22 lines (cap 20)" \
    "CLAUDE.md: points at the rules directory")" "the agent files"
  assert_eq "$(survey_part "taken paths" | sed 1d)" ".claude/rules/work-loop.md: differs from the file bin-stubs ships" \
    "a rule of the repo's with a name bin-stubs ships"
  assert_eq "$(survey_part git)" "$(printf '%s\n' "core.hooksPath: .husky" "hook: .husky/pre-commit" \
    "hook: .pre-commit-config.yaml" "hook: hooks/pre-push" "ci: .github/workflows/ci.yml" "ci: .gitlab-ci.yml")" \
    "the hooks and CI files"
  assert_eq "$(survey_part "text files over 65536 bytes")" "data/structure.sql: 70000 bytes" "the big text files"

  printf '{}\n' >"$repo/.claude/settings.json"
  survey "$repo"
  assert_eq "$(survey_part "agent files" | sed -n 3p)" ".claude/settings.json: 0 allow, 0 deny, hooks on nothing" "settings with no hooks"
  printf 'not json\n' >"$repo/.claude/settings.json"
  survey "$repo"
  assert_eq "$(survey_part "agent files" | sed -n 3p)" ".claude/settings.json: not valid JSON" "settings that are not JSON"
}
