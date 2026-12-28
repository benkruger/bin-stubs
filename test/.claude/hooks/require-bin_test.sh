#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load hook_forms

hook_on() {
  run_log "$BIN_STUBS/.claude/hooks/require-bin" <<<"$(jq -n --arg c "$1" "{tool_input:{command:\$c}}")"
}

test_hooks() {
  say "hooks"
  local cmd
  for cmd in "bun test" "cd app && cargo build" "bundle exec rubocop -A" \
    "RAILS_ENV=test bundle exec rails test" "npx biome check ." "uv run pytest" \
    "xcrun swift-format lint Sources" "ls; /opt/homebrew/bin/ruff check ." \
    "env cargo test" "time cargo test" "command cargo test" "exec cargo test" "nice -n 5 cargo test" "python -m pytest" \
    "uv run python3 -m mypy src" "echo \$(cargo test)" "echo \`cargo test\`" "bin/lint & cargo test" \
    "(cargo test)" "echo \"\$(cargo test)\"" "if true; then cargo test; fi" "{ cargo test; }" "! cargo test" \
    "for f in a; do cargo test; done" "while cargo test; do :; done" "sh -c \"cd app && cargo test\"" \
    "bash -c 'cargo test' arg0" "sh -ec \"cargo test\"" "npx --yes vitest run" "npx @biomejs/biome check ." "npx prettier@3 --check ." \
    "npm exec -- biome check" "uv run --frozen pytest" "xcrun --sdk macosx swift build" \
    "uvx ruff check ." "timeout -s KILL 60 cargo test" "ls | xargs -n 1 cargo test" "stdbuf -oL cargo test" \
    "eval cargo test" "eval \"true; cargo test\"" ">/dev/null cargo test" "2>&1 cargo test" "</dev/null cargo test" \
    "node node_modules/.bin/tsc" "node --require ./x.js node_modules/vitest/vitest.mjs run" \
    "find . -name x -exec cargo test \\;" "find . -execdir cargo test {} +" "arch -arm64 cargo test" \
    "caffeinate -i cargo test" "sudo -u me cargo test" "script -q /dev/null cargo test" "env A=1 cargo test" \
    "/usr/bin/time -o /dev/null cargo test" "ls | xargs -J % cargo test %" "bundle exec rails t" "bin/rails t" \
    "bundle exec rails test:all" "bin/rails test:system" "bundle exec rake test" "bin/rake" "bundle exec rake" \
    "rake test:models" "rake default" "bin/rails db:test:prepare test" "bundle exec rails db:migrate test" \
    "bin/rails TEST=test/models/user_test.rb" "rake 'test[]'" "bundle exec minitest" "ruby bin/rails test" "ruby -S rake test" \
    "ruby -Itest test/models/user_test.rb" 'echo \"; cargo test' '\cargo test' $'cd app\ncargo test' $'echo hi # it\'s\ncargo test' \
    $'cat <<EOF\nit\'s\nEOF\ncargo test' $'cat <<EOF\n$(cargo test)\nEOF' 'echo "a\" b"; cargo test'; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: call the bin/ script" "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "c=cargo; \$c test" "c=car; \${c}go test" "\$(echo cargo) test" "bash -c \"\$cmd\"" \
    "npx \$tool" "python -m \$mod" "node \"\$f\"" "ruby \"\$f\"" "rake \"\$task\""; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: a command whose name or options come from" "${LAST_LOG}" || die "no expansion block message for: $cmd"
  done
  for cmd in "echo \"\$( (true); cargo test )\"" "echo \"\$(echo \$((1+1)); cargo test)\"" "echo \${line%% #*}; cargo test" \
    $'bash <<\'EOF\'\ncargo test\nEOF' $'bash <<EOF\ncargo test\nEOF' $'sh -s <<EOF\ngit commit -m x\nEOF' "bash <<<'cargo test'" \
    "bash -o pipefail -c 'cargo test'" "a=commit; git \$a -m x" "{cargo,test}" "/opt/homebrew/bin/carg? test" \
    "echo '>'& cargo test" "git 2>/dev/null commit -m x" "function f { cargo test; }; f" "trap 'git commit -m x' EXIT" \
    "python -u -m pytest" "python -mpytest" "echo 'x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "^Blocked: " "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "git commit -m x" "cd app && git commit -am x" \
    "git -C app commit -m x" "git -c user.name=x commit" "'git' commit -m x" \
    "sh -c \"git commit -m x\"" "GIT_DIR=. /usr/bin/git commit" "env git commit -m x" \
    "eval \"git commit -m x\"" "find . -name x -exec git commit -m x \\;" "2>/dev/null git commit -m x" \
    'echo \"; git commit -m x' "git update-ref refs/heads/main abc123" "git cherry-pick abc" "git revert HEAD" "git am x.patch"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: commit with bin/commit" "${LAST_LOG}" || die "no commit block message for: $cmd"
  done
  for cmd in "git merge feature" "git merge --squash feature" "git merge --ff-only feature" "git merge main feature" \
    "git -C /repo merge feature" "cd /repo; git merge --no-edit feature" "git merge -m main feature" "git merge origin/feature" \
    "git merge feature -m 'Land it'" "git merge FETCH_HEAD" "git merge abc123"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: git merge takes only main.*bin/complete" "${LAST_LOG}" || die "no merge block message for: $cmd"
  done
  for cmd in "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=x git status" \
    "git config alias.zz 'commit --no-verify'" "git zz -m x" "git -c alias.zz=commit zz -m x" "git -c \"\$x\" status" "git rebase main" \
    "git history reword HEAD" "git filter-branch" "git replace --graft HEAD" "git branch -f main abc" "git branch -M feature main" \
    "git switch -C main abc" "git checkout -B main abc" "git reset --hard abc" "git worktree add -B main /tmp/x abc" \
    "git -c core.fsmonitor='cargo test' status" "GIT_EXTERNAL_DIFF=x git diff" "git config core.hooksPath x" \
    "git config set core.hooksPath x" "git config --add alias.zz 'commit --no-verify'" "git config --unset core.hooksPath" \
    "git config --type bool core.hooksPath x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "^Blocked: " "${LAST_LOG}" || die "no block message for: $cmd"
  done
  for cmd in "git -C $WORK status" "git -c color.ui=never log" "git -c core.pager=cat log" "git -c core.quotepath=off diff" "git --version" \
    "git cherry-pick --abort" "git revert --abort" "git am --abort" "GIT_CONFIG_NOSYSTEM=1 git status" \
    "git config user.name" "git config --get alias.ci" "git branch -d old" \
    "git config remote.origin.url" "git config --show-origin core.hooksPath" "git config --local core.hooksPath" \
    "git config --type=bool core.bare" "git config --file .gitmodules submodule.x.url" \
    "git config --blob HEAD:.gitmodules submodule.x.url" "git config --get-urlmatch http https://x" \
    "git config get core.hooksPath" "git config user.name 'A Person'" "git config -t bool core.bare" \
    "git config user.email \"\$EMAIL\"" "git config --get \"remote.\$r.url\"" "git config --help" \
    "git switch main" "git fetch origin" "git merge main" "git merge --no-edit main" "git merge main --no-edit" \
    "git merge -F - main" "git merge -m 'Take feature in' main" "git merge -X ours main" "git merge --strategy-option=ours main" "git merge origin/main" \
    "git merge" "git merge --abort" "git merge --quit" "git merge --continue" \
    "git merge-base main feature" "git pull" "git pull origin main" "git pull --ff-only" "git log --oneline -3"; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  for cmd in "git --no-pager clean -fd" "git -C . checkout main" "git --no-pager stash" "git -c color.ui=never restore a" \
    "git stash pop" "git switch --discard-changes main" "git switch -f main" "git worktree remove --force .worktrees/x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: git checkout, restore, clean and stash" "${LAST_LOG}" || die "no discard block message for: $cmd"
  done
  for cmd in "npm test" "npm tst" "npm it" "npm run-script test" "npm run lint" "npm install" \
    "npm i lodash" "uv sync" "uv pip install x" "uv tool install ruff" "uv lock" "bundle" "bundle install" "bundle update" \
    "pip install x" "python3 -m pip install x" "gem install rails" "npm version patch" "npm audit fix" "npm --prefix web test" \
    "npm i -g npm@11 lodash"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: npm, uv and bundle" "${LAST_LOG}" || die "no package-manager block message for: $cmd"
  done
  for cmd in "bin/stamp-rules .claude/rules/a.md" "./bin/stamp-rules" "cd app && bin/stamp-rules" \
    "bash bin/stamp-rules a.md" "sh -x bin/stamp-rules a.md" ". bin/stamp-rules a.md" "source bin/stamp-rules a.md" \
    "find .claude/rules -name a.md -exec bin/stamp-rules {} +" "eval bin/stamp-rules a.md"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: only bin/commit stamps rules" "${LAST_LOG}" || die "no stamp block message for: $cmd"
  done
  for cmd in "bin/ci --force" "./bin/ci --force" "bin/ci --changed --force" "bin/ci --jobs 2 --force" \
    "cd app && bin/ci --force" "time bin/ci --force" "caffeinate -i bin/ci --force" "bash bin/ci --force" \
    "sh -c 'bin/ci --force'" "bin/ci '--force'" "bin/_shell/ci --force" "\"\$(git rev-parse --show-toplevel)/bin/ci\" --force" \
    "bin/ci --force 2>&1 | tail -n 5" "bin/_root-tests --force"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: bin/ci --force makes steps" "${LAST_LOG}" || die "no rerun block message for: $cmd"
  done
  for cmd in "bin/ci --changed" "bin/ci --jobs 2" "bin/test --force" \
    "echo bin/ci --force" "grep -n -e --force bin/ci" "bin/_root-tests" "bin/_root-tests checks/glob-latest" \
    "bin/format --check"; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  for cmd in "rm -rf .git/ci-passes" "touch .git/ci-passes/test-abc" "cd .git/ci-passes" "ls /repo/.git/ci-passes/" \
    "find .git/ci-passes -type f -delete" "rm -f \"\$(git rev-parse --git-common-dir)/ci-passes/test-abc\"" \
    "bash -c 'rm -rf .git/ci-passes'" "cp x ../../.git/ci-passes/lint-abc" \
    "cd app && touch ../.git/ci-passes/build-abc" "mv .git/ci-passes /tmp/gone" \
    "sudo rm -rf .git/ci-passes" "find . -path '*/ci-passes/*' -delete"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: .git/ci-passes holds the passes bin/ci saved" "${LAST_LOG}" || die "no saved-pass block message for: $cmd"
  done
  for cmd in "grep -rn ci-passes bin" "bin/test test/bin/lib/passes_test.sh" "git log -- bin/lib/passes.sh" "ls .git" \
    "echo ci-passes"; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  for cmd in "mkdir -p /private/tmp/claude-501/s/8544/scratchpad/audit" "echo x >/tmp/claude-501/-repo/8544/scratchpad/x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: nothing in bin/ wipes the scratchpad" "${LAST_LOG}" || die "no session folder block message for: $cmd"
  done
  hook_on "cat /private/tmp/claude-501/-repo/8544/tasks/b1.output"
  assert_rc 0 "require-bin should allow reading a background command's output"
  for cmd in "sed -i '' 's/a/b/' f" "sed -i.bak 's/a/b/' f" "sed -Ei 's/a/b/' f" "sed -n -i 's/a/b/' f" \
    "sed --in-place 's/a/b/' f" "sed --in-place=.bak 's/a/b/' f" "sed -I '' 's/a/b/' f" "gsed -i 's/a/b/' f" \
    "/usr/bin/sed -i '' 's/a/b/' f" "sed -e 's/a/b/' -i f" "perl -pi -e 's/a/b/' f" "perl -0777 -pi -e 's/a/b/' f" \
    "perl -i.bak -pe 's/a/b/' f" "perl -i -pe 's/a/b/' f" "perl -0pi -e 's/a/b/' f" \
    "ruby -pi -e 'sub(/a/, %q(b))' f" "gawk -i inplace '{print}' f" "gawk -iinplace '{print}' f" \
    "awk --include=inplace '{print}' f" "find . -name f -exec sed -i 's/a/b/' {} +" "ls | xargs sed -i 's/a/b/'" \
    "env sed -i 's/a/b/' f" "bash -c \"sed -i 's/a/b/' f\"" "cd x && perl -pi -e 's/a/b/' f"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: sed -i, perl -i, ruby -i and awk -i inplace" "${LAST_LOG}" || die "no in-place block message for: $cmd"
  done
  for cmd in "CI=1 bin/ci" "env FLOW_CHECKED_APP=x bin/lint" "export CI=1" "declare -x CI=1; bin/ci" \
    "typeset -x FLOW_CHECKED_APP=x; bin/lint" "local CI=1" "CI+=1 bin/ci" "FLOW_CHECKED_APP+=web bin/lint" \
    "export CI+=1" "declare -x CI+=1; bin/ci" "typeset -x FLOW_CHECKED_APP+=/repo/web; bin/lint" 'echo \"; CI=1 bin/ci'; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: CI and FLOW_CHECKED_APP" "${LAST_LOG}" || die "no check-skip block message for: $cmd"
  done
  for cmd in "git push -fu origin main" "git push -uf origin main" "git -C . push -uf origin main" \
    "git push --force-with-lease origin main" "git push origin +main" "cd app && git push -f" "git push --mirror origin" \
    "git push --mirror" "git push origin --mirror" "git remote add --mirror=push bk x"; do
    hook_on "$cmd"
    assert_rc 2 "require-bin should block: $cmd"
    grep -q "Blocked: a force push" "${LAST_LOG}" || die "no force-push block message for: $cmd"
  done
  for cmd in "bin/test src/add.ts" "bin/ci --typescript" "git status" \
    "bundle exec rails runner 1" "npm view lodash" "npm --version" "npm ls" "bundle list" "uv tree" \
    "npm install -g npm@11.2.0" "npm i --global npm@11" "uv python install 3.12" \
    "uv python pin 3.12" "npm --prefix web view lodash" "npm -w web ls" "bundle -v" "uv pip list" \
    "uv lock --check" "uv sync --check" "npm version" "npm audit" "ls -la" "git log --grep commit" \
    $'bin/commit --no-push feat <<\'EOF\'\nRun git commit --amend\nEOF' "grep -n \"a\|bun test\" README.md" "echo 'cargo test'" \
    "command -v cargo" "ls >/dev/null 2>&1" "bin/ci 2>&1 | tail -n 5" "node --version" "eval echo hi" \
    "find . -name '*.md' -exec grep -l x {} +" "eval \"\$(ssh-agent -s)\"" "for f in bin/*; do bash -n \"\$f\"; done" "caffeinate -i bin/ci" \
    "script -q /dev/null bin/ci" "sudo -u me bin/ci" "git push -u origin main" "git push -u origin \"\$(git branch --show-current)\"" "git push -o ci.skip origin main" \
    "git push -oforce=x origin main" $'cat <<\'EOF\'\n$(cargo test)\nEOF' "echo '\$(cargo test)'" "echo \$HOME" \
    "cd \"\$(git rev-parse --show-toplevel)\"" "echo \"it's # not a comment\"" \
    "\"\$HOME/.local/bin/flow-pro\" commit main /tmp/m" "source \"\$HOME/.nvm/nvm.sh\"" ". \"\$VENV/bin/activate\"" \
    "\"\$(git rev-parse --show-toplevel)/bin/ci\"" "export PATH=\"\$HOME/bin:\$PATH\"" "[ -f x ] && echo yes" \
    "ls -la *.md" "echo {a,b}" $'cat <<\'EOF\' >/tmp/x\n$(cargo test)\nEOF' "find \"\$dir\" -name '*.md'" \
    "python3 \"\$HOME/x.py\"" "bash \"\$HOME/bin/x.sh\"" "echo a | xargs" "trap 'rm -f \"\$tmp\"' EXIT" \
    "read -r line <<<x" "python3 -c 'print(1)'" "python3 --version" "node -e 'console.log(1)'" "printf 'a\\tb' \$'\\t'" "ls | xargs -n1 echo" "stdbuf -o L bin/ci" \
    "/usr/bin/time -o /tmp/t bin/ci" "ls | xargs -J % echo %" "bin/rake -T" "bundle exec rake db:migrate" \
    "rake routes" "bin/rails db:migrate" "bin/rails console" "bin/rails generate model Test" "sed -n '1,5p' f" "sed 's/-i/x/' f" \
    "sed -e 's/a/-i/' f" "perl -Mstrict -e 'print 1'" "perl -ne 'print if /i/' f" "perl -le 'print 1'" \
    "perl -Ilib -e 1" "perl script.pl -i" "ruby -e 'puts 1'" "awk -F: '{print \$1}' f" "gawk -v i=1 '{print}' f" \
    $'cat <<EOF\nhello $HOME\nEOF' $'cat <<"EOF"\nhi\nEOF' $'cat <<-EOF\n\thello\n\tEOF' $'cat <<EOF\n$(\n  echo hi\n)\nEOF' $'cat <<EOF\nEOF' \
    $'cat <<EOF\nEOF is near (really)\nEOF' $'cat <<EOF\na\\\\\nEOF' $'cat <<EOF\nfoo\\\nbar\nEOF\nls' \
    $'x=$(cat <<EOF\nhi\nEOF\n)' $'x=$(cat <<EOF\nEOF is near {really}\nEOF\n)' $'cat <<A <<B\na\nA\nb\nB' \
    $'cat <<EOF\n$(cat <<IN\ninner\nIN\n)\nEOF'; do
    hook_on "$cmd"
    assert_rc 0 "require-bin should allow: $cmd"
  done
  mkdir -p "$WORK/no-shfmt"
  ln -sf "$(command -v jq)" "$WORK/no-shfmt/jq"
  run_log env PATH="$WORK/no-shfmt:/usr/bin:/bin" "$BIN_STUBS/.claude/hooks/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
  assert_rc 2 "require-bin with no shfmt"
  grep -qx "require-bin hook: shfmt is not installed, so no command can be checked; a person has to run brew install shfmt" "${LAST_LOG}" ||
    die "require-bin ran with no shfmt to read the command"
}

hook_allows() { hook_answers 0 "" "$@"; }

test_hook_unread() {
  say "require-bin refuses a command it could not read"
  run_log "$BIN_STUBS/.claude/hooks/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
  assert_rc 0 "require-bin on a whole request"
  run_log "$BIN_STUBS/.claude/hooks/require-bin" < <(printf '{"tool_input":\n')
  assert_rc 2 "require-bin on a request cut short"
  grep -qx "require-bin hook: could not check the command" "${LAST_LOG}" || die "require-bin did not say it could not check"
}

test_hook_tools() {
  say "require-bin refuses every tool a bin/ script wraps"
  hook_blocks "call the bin/ script that wraps svelte-check" "npx svelte-check" "./node_modules/.bin/svelte-check --fail-on-warnings"
  hook_blocks "call the bin/ script that wraps playwright test" "npx playwright test" "node_modules/.bin/playwright test" \
    "npx playwright@1.50 test e2e/a.spec.ts"
  hook_blocks "call the bin/ script that wraps bundler-audit" "bundle exec bundler-audit check"
  hook_blocks "call the bin/ script that wraps bundle-audit" "bundle-audit update"
  hook_blocks "call the bin/ script that wraps zeitwerk:check" "bin/rails zeitwerk:check" "bundle exec rails zeitwerk:check" \
    "rake zeitwerk:check" "bundle exec rake db:version zeitwerk:check"
  hook_blocks "call the bin/ script that wraps rustfmt" "rustfmt src/main.rs" "rustfmt --check src/main.rs"
  hook_blocks "call the bin/ script that wraps cargo-" "cargo-fmt" "cargo-llvm-cov llvm-cov"
  hook_blocks "call the bin/ script that wraps node --test" "node --test" "node --test tests/add.test.js" "node --import tsx --test a.ts" \
    "npx tsx --test src/a.test.ts" "tsx --test a.ts"
  hook_allows "npx tsx a.ts --test" "npx tsx watch a.ts" "npx tsx \"\$f\""
  hook_blocks "call the bin/ script that wraps coverage" "coverage run -m pytest" "python -m coverage run -m pytest"
  hook_allows "npx playwright show-report /tmp/x" "npx playwright show-trace t.zip" "npx playwright install chromium" \
    "rustfmt --help" "cargo --help" "npx eslint --help" "npx playwright --version" "node app.js --test" "command -v rustfmt"
}

test_hook_runners() {
  say "require-bin finds the tool behind a runner's option"
  hook_blocks "call the bin/ script that wraps" "uv run --group dev pytest" "uv run --extra dev python -m pytest" \
    "uv run --env-file .env pytest" "uv run --extra=dev pytest" "uv run --all-extras pytest" "uv run -- pytest" \
    "bundle --gemfile Gemfile exec rspec" "npm exec -- vitest" "npx -p typescript tsc" "npx --no-install vitest"
  hook_blocks "npm, uv and bundle" "npm --loglevel silent test"
  hook_allows "uv run --extra dev python x.py" "uv run --env-file .env uvicorn app:app" "uv run --locked python x.py" \
    "uv run --with ruff python x.py" "uv tool list" "npm --loglevel silent view lodash" "npm --json view lodash" \
    "bundle --gemfile Gemfile list" "npx --package cowsay cowsay hi" "xcrun --sdk macosx --show-sdk-path"
}

test_hook_pull() {
  say "require-bin refuses a pull that rebases"
  hook_blocks "git pull --rebase rewrites the branch's commits; pull without --rebase, or run git merge main." "git pull --rebase" \
    "git pull -r origin main" "git pull --rebase=interactive" "git pull --rebase --autostash origin main"
  hook_allows "git pull" "git pull --ff-only" "git pull --rebase=false" "git pull --no-rebase" "git pull --recurse-submodules" \
    "git pull origin main" "git pull -s recursive origin main" "git pull --all"
}

test_hook_landing() {
  say "require-bin refuses a pull that would land a branch on main"
  local main branch
  main="$(mktemp -d "$WORK/landing.XXXXXX")"
  branch="$(mktemp -d "$WORK/landing.XXXXXX")"
  git init -q -b main "$main"
  git init -q -b work "$branch"
  hook_blocks "git merge takes only main" "cd $main; git pull origin work" "cd $main && git pull --ff-only origin work" \
    "git -C $main pull origin work" "cd $main; git pull origin main work" "cd $main; git switch main; git pull origin work" \
    "cd $main; git fetch; git pull origin work" "cd $main; cd .; git pull --depth 1 origin work" \
    "cd $main; git switch -q main; git pull origin work"
  hook_allows "cd $main; git switch -q work; git pull origin work" "cd $main; git switch main; cd $branch; git pull origin work" \
    "cd $main; git pull origin main" "cd $main; git pull" "cd $main; git pull --depth 1 -X ours origin main" \
    "cd $main; git pull origin refs/heads/main" "cd $main; git pull origin main:refs/remotes/origin/main" "cd $branch; git pull origin work" \
    "git -C $branch pull origin other" "cd $main; cd $branch; git pull origin work" "(cd $main; ls); cd $branch; git pull origin work" \
    "cd $main; cd \"\$x\"; git pull origin work" "cd; git pull origin main" "cd $main; git -C \"\$x\" pull origin work" \
    "cd $main; git switch work; git pull origin work" "cd $main && git switch -c work && git pull origin work" \
    "cd $main; git switch -c work main; git pull origin work" "cd $main; git checkout -b work; git pull origin work" \
    "cd $main; b=main; git pull origin \$b" "cd $main; git pull origin \"\$b\""
  hook_blocks "a command whose name or options" "git merge \"\$branch\""
  hook_allows "ls | xargs git add" "git fetch ../other x" "git branch -D x" "git rm -f x" "git apply -R x.patch"
}

test_hook_launchers() {
  say "require-bin finds the tool behind a program that launches another"
  hook_blocks "call the bin/ script that wraps" "rustup run nightly cargo test" "rbenv exec bundle exec rspec" "poetry run pytest" \
    "pipx run ruff check ." "setsid cargo test"
  hook_allows "rustup show" "rustup run nightly rustc -V" "rbenv versions" "poetry show" "pipx list" "pipx run cowsay hi" \
    "find . -name '*.py' -exec python3 {} \\;"
}

test_hook_installs() {
  say "require-bin refuses an install and allows a command that only reads"
  hook_blocks "npm, uv and bundle" "bundle --jobs 4" "bundle --quiet" "pip -q install x" "pip3.12 install x" "pipx install x" \
    "pipx uninstall x" "npm r lodash" "npm u" "npm unpublish x" "bundle i" "bundle package"
  hook_blocks "call the bin/ script that wraps rspec" "bundle e rspec"
  hook_allows "bundle ls" "bundle info rails" "bundle e ruby -e 1" "bundle --version" "bundle -v" \
    "bundle --help" "bundle -h" "pip --version" "pip list" "pip -q list" "pip3.12 show x" "pip show install" "gem list" "gem info rails" \
    "npm root" "npm prefix" "npm view lodash" "npm v lodash" "npm install -g npm@11.2.0" "npm pkg get version" "npm ls --all" "npm la" \
    "npm outdated" "npm why lodash" "npm explain lodash" "npm config get registry" "npm c get registry" "npm search x" "npm whoami" \
    "npm login" "npm pack --dry-run" "npm init -y" "npm help install" "npm -v" "npm x -- cowsay hi" "npm cache verify" \
    "npm trust list" "npm hook ls"
}

test_hook_git_reads() {
  say "require-bin lets git read what it keeps it from changing"
  hook_allows "git stash list" "git stash show -p" "git clean -n" "git clean -nd" "git clean --dry-run -d" "git checkout -b feature" \
    "git checkout -q -b feature origin/main" "git checkout -b \"\$name\"" "echo tmp >>.git/info/exclude"
  hook_blocks "git reset" "git reset" "git reset HEAD f" "git reset --hard" "git -C . reset --soft HEAD~1"
  hook_blocks "git checkout, restore, clean and stash" "git stash" "git stash drop" "git stash push" "git clean -fd" \
    "git checkout main" "git checkout -b x -f" "git checkout -- f"
  hook_blocks "commit with bin/commit" "git replace -d abc" "git replace a b" "git rebase main" "git am x.patch" "git checkout -B x"
}

test_hook_git_writes() {
  say "require-bin refuses a write into .git/"
  hook_blocks "writing into .git/" "cp x .git/hooks/pre-commit" "cp x .git/config" "echo x >>.git/config" \
    "cp x \"\$(git rev-parse --show-toplevel)/.git/hooks/pre-commit\"" "echo x >.git/hooks/pre-push" "cd .git; echo x >config" \
    "mv .git/hooks/pre-commit /tmp/x" "mv x .git/config" "echo x | tee .git/config" "echo x | tee -a /tmp/a .git/hooks/x" \
    "ln -s ../../x .git/hooks/pre-commit" "install -m 755 x .git/hooks/pre-commit" "rm .git/hooks/pre-commit" \
    "sudo cp x .git/config" "find . -name x -exec cp {} .git/hooks/ \\;"
  hook_allows "rm -f .git/index.lock" "rm -f \"\$root\"/.git/*.lock" "cp .git/config /tmp/config.bak" "cp -r .git/hooks /tmp/hooks" \
    "cat .git/config" "ls .git/hooks" "rm -rf /tmp/x" "cp x .github/config" "cp hooks/a .githooks/a" "mv a b" "tee /tmp/x" \
    "git fetch --tags origin" "git fetch origin main:main" "git pull origin main"
}

run_tests test_hooks test_hook_unread test_hook_tools test_hook_runners test_hook_pull test_hook_landing test_hook_launchers test_hook_installs test_hook_git_reads test_hook_git_writes
