#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load hook_forms

test_hooks() {
  say "hooks"
  hook_blocks "call the bin/ script" "bun test" "cd app && cargo build" "bundle exec rubocop -A" \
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
    $'cat <<EOF\nit\'s\nEOF\ncargo test' $'cat <<EOF\n$(cargo test)\nEOF' 'echo "a\" b"; cargo test'
  hook_blocks "a command whose name or options come from" "c=cargo; \$c test" "c=car; \${c}go test" "\$(echo cargo) test" "bash -c \"\$cmd\"" \
    "npx \$tool" "python -m \$mod" "node \"\$f\"" "ruby \"\$f\"" "rake \"\$task\""
  hook_blocks "" "echo \"\$( (true); cargo test )\"" "echo \"\$(echo \$((1+1)); cargo test)\"" "echo \${line%% #*}; cargo test" \
    $'bash <<\'EOF\'\ncargo test\nEOF' $'bash <<EOF\ncargo test\nEOF' $'sh -s <<EOF\ngit commit -m x\nEOF' "bash <<<'cargo test'" \
    "bash -o pipefail -c 'cargo test'" "a=commit; git \$a -m x" "{cargo,test}" "/opt/homebrew/bin/carg? test" \
    "echo '>'& cargo test" "git 2>/dev/null commit -m x" "function f { cargo test; }; f" "trap 'git commit -m x' EXIT" \
    "python -u -m pytest" "python -mpytest" "echo 'x"
  hook_blocks "commit with commit <branch>" "git commit -m x" "cd app && git commit -am x" \
    "git -C app commit -m x" "git -c user.name=x commit" "'git' commit -m x" \
    "sh -c \"git commit -m x\"" "GIT_DIR=. /usr/bin/git commit" "env git commit -m x" \
    "eval \"git commit -m x\"" "find . -name x -exec git commit -m x \\;" "2>/dev/null git commit -m x" \
    'echo \"; git commit -m x' "git update-ref refs/heads/main abc123" "git cherry-pick abc" "git revert HEAD" "git am x.patch"
  hook_blocks "git merge takes only main, as in git merge main; land a branch on main with finish" "git merge feature" "git merge --squash feature" "git merge --ff-only feature" "git merge main feature" \
    "git -C /repo merge feature" "cd /repo; git merge --no-edit feature" "git merge -m main feature" "git merge origin/feature" \
    "git merge feature -m 'Land it'" "git merge FETCH_HEAD" "git merge abc123"
  hook_blocks "" "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=x git status" \
    "git config alias.zz 'commit --no-verify'" "git zz -m x" "git -c alias.zz=commit zz -m x" "git -c \"\$x\" status" \
    "git history reword HEAD" "git filter-branch" "git replace --graft HEAD" "git branch -f main abc" "git branch -M feature main" \
    "git switch -C main abc" "git checkout -B main abc" "git reset --hard abc" "git worktree add -B main /tmp/x abc" \
    "git -c core.fsmonitor='cargo test' status" "GIT_EXTERNAL_DIFF=x git diff" "git config core.hooksPath x" \
    "git config set core.hooksPath x" "git config --add alias.zz 'commit --no-verify'" "git config --unset core.hooksPath" \
    "git config --type bool core.hooksPath x"
  hook_allows "git -C $WORK status" "git -c color.ui=never log" "git -c core.pager=cat log" "git -c core.quotepath=off diff" "git --version" \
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
    "git merge-base main feature" "git log --oneline -3"
  hook_blocks "git checkout, restore, clean and stash" "git --no-pager clean -fd" "git -C . checkout main" "git --no-pager stash" "git -c color.ui=never restore a" \
    "git stash pop" "git switch --discard-changes main" "git switch -f main" "git worktree remove --force .worktrees/x"
  hook_blocks "npm, uv and bundle" "npm test" "npm tst" "npm it" "npm run-script test" "npm run lint" "npm install" \
    "npm i lodash" "uv sync" "uv pip install x" "uv tool install ruff" "uv lock" "bundle" "bundle install" "bundle update" \
    "pip install x" "python3 -m pip install x" "gem install rails" "npm version patch" "npm audit fix" "npm --prefix web test" \
    "npm i -g npm@11 lodash"
  hook_blocks "only commit stamps rules" "stamp-rules .claude/rules/a.md" "cd app && stamp-rules" \
    "find .claude/rules -name a.md -exec stamp-rules {} +" "eval stamp-rules a.md"
  hook_blocks "bin/ci --force makes steps" "bin/ci --force" "./bin/ci --force" "bin/ci --changed --force" "bin/ci --lint --force" \
    "cd app && bin/ci --force" "time bin/ci --force" "caffeinate -i bin/ci --force" "bash bin/ci --force" \
    "sh -c 'bin/ci --force'" "bin/ci '--force'" "shell/bin/ci --force" "\"\$(git rev-parse --show-toplevel)/bin/ci\" --force" \
    "bin/ci --force 2>&1 | tail -n 5"
  hook_allows "bin/ci --changed" "bin/ci --test web" "echo bin/ci --force" "grep -n -e --force bin/ci" \
    "bin/ci --format --fix"
  hook_blocks ".git/ci-passes holds the passes bin/ci saved" "rm -rf .git/ci-passes" "touch .git/ci-passes/test-abc" "cd .git/ci-passes" "ls /repo/.git/ci-passes/" \
    "find .git/ci-passes -type f -delete" "rm -f \"\$(git rev-parse --git-common-dir)/ci-passes/test-abc\"" \
    "bash -c 'rm -rf .git/ci-passes'" "cp x ../../.git/ci-passes/lint-abc" \
    "cd app && touch ../.git/ci-passes/build-abc" "mv .git/ci-passes /tmp/gone" \
    "sudo rm -rf .git/ci-passes" "find . -path '*/ci-passes/*' -delete"
  hook_allows "grep -rn ci-passes bin" "bin/ci --test web/tests/passes.test.ts" "git log -- shell/bin/lib/gate.sh" "ls .git" \
    "echo ci-passes" "cat /private/tmp/claude-501/-repo/8544/tasks/b1.output"
  hook_blocks "nothing wipes the scratchpad" "mkdir -p /private/tmp/claude-501/s/8544/scratchpad/audit" "echo x >/tmp/claude-501/-repo/8544/scratchpad/x"
  hook_blocks "sed -i, perl -i, ruby -i and awk -i inplace" "sed -i '' 's/a/b/' f" "sed -i.bak 's/a/b/' f" "sed -Ei 's/a/b/' f" "sed -n -i 's/a/b/' f" \
    "sed --in-place 's/a/b/' f" "sed --in-place=.bak 's/a/b/' f" "sed -I '' 's/a/b/' f" "gsed -i 's/a/b/' f" \
    "/usr/bin/sed -i '' 's/a/b/' f" "sed -e 's/a/b/' -i f" "perl -pi -e 's/a/b/' f" "perl -0777 -pi -e 's/a/b/' f" \
    "perl -i.bak -pe 's/a/b/' f" "perl -i -pe 's/a/b/' f" "perl -0pi -e 's/a/b/' f" \
    "ruby -pi -e 'sub(/a/, %q(b))' f" "gawk -i inplace '{print}' f" "gawk -iinplace '{print}' f" \
    "awk --include=inplace '{print}' f" "find . -name f -exec sed -i 's/a/b/' {} +" "ls | xargs sed -i 's/a/b/'" \
    "env sed -i 's/a/b/' f" "bash -c \"sed -i 's/a/b/' f\"" "cd x && perl -pi -e 's/a/b/' f"
  hook_blocks "CI and FLOW_CHECKED_APP" "CI=1 bin/ci" "env FLOW_CHECKED_APP=x bin/lint" "export CI=1" "declare -x CI=1; bin/ci" \
    "typeset -x FLOW_CHECKED_APP=x; bin/lint" "local CI=1" "CI+=1 bin/ci" "FLOW_CHECKED_APP+=web bin/lint" \
    "export CI+=1" "declare -x CI+=1; bin/ci" "typeset -x FLOW_CHECKED_APP+=/repo/web; bin/lint" 'echo \"; CI=1 bin/ci'
  hook_blocks "a force push" "git push -fu origin main" "git push -uf origin main" "git -C . push -uf origin main" \
    "git push --force-with-lease origin main" "git push origin +main" "cd app && git push -f" "git push --mirror origin" \
    "git push --mirror" "git push origin --mirror" "git remote add --mirror=push bk x"
  hook_allows "bin/ci --test src/add.ts" "git status" \
    "bundle exec rails runner 1" "npm view lodash" "npm --version" "npm ls" "bundle list" "uv tree" \
    "npm i --global npm@11" "uv python install 3.12" \
    "uv python pin 3.12" "npm --prefix web view lodash" "npm -w web ls" "uv pip list" \
    "uv lock --check" "uv sync --check" "npm version" "npm audit" "ls -la" "git log --grep commit" \
    $'commit --no-push feat <<\'EOF\'\nRun git commit --amend\nEOF' "grep -n \"a\|bun test\" README.md" "echo 'cargo test'" \
    "command -v cargo" "ls >/dev/null 2>&1" "bin/ci 2>&1 | tail -n 5" "node --version" "eval echo hi" \
    "find . -name '*.md' -exec grep -l x {} +" "eval \"\$(ssh-agent -s)\"" "for f in bin/*; do bash -n \"\$f\"; done" "caffeinate -i bin/ci" \
    "script -q /dev/null bin/ci" "sudo -u me bin/ci" "git push -u origin main" "git push -u origin \"\$(git branch --show-current)\"" "git push -o ci.skip origin main" \
    "git push -oforce=x origin main" $'cat <<\'EOF\'\n$(cargo test)\nEOF' "echo '\$(cargo test)'" "echo \$HOME" \
    "cd \"\$(git rev-parse --show-toplevel)\"" "echo \"it's # not a comment\"" \
    "export PATH=\"\$HOME/bin:\$PATH\"" "[ -f x ] && echo yes" \
    "ls -la *.md" "echo {a,b}" $'cat <<\'EOF\' >/tmp/x\n$(cargo test)\nEOF' "find \"\$dir\" -name '*.md'" \
    "echo a | xargs" "trap 'rm -f \"\$tmp\"' EXIT" "read -r line <<<x" "python3 --version" "printf 'a\\tb' \$'\\t'" "ls | xargs -n1 echo" "stdbuf -o L bin/ci" \
    "/usr/bin/time -o /tmp/t bin/ci" "ls | xargs -J % echo %" "bin/rake -T" "bundle exec rake db:migrate" \
    "rake routes" "bin/rails db:migrate" "bin/rails console" "bin/rails generate model Test" "sed -n '1,5p' f" "sed 's/-i/x/' f" \
    "sed -e 's/a/-i/' f" "awk -F: '{print \$1}' f" "gawk -v i=1 '{print}' f" \
    $'cat <<EOF\nhello $HOME\nEOF' $'cat <<"EOF"\nhi\nEOF' $'cat <<-EOF\n\thello\n\tEOF' $'cat <<EOF\n$(\n  echo hi\n)\nEOF' $'cat <<EOF\nEOF' \
    $'cat <<EOF\nEOF is near (really)\nEOF' $'cat <<EOF\na\\\\\nEOF' $'cat <<EOF\nfoo\\\nbar\nEOF\nls' \
    $'x=$(cat <<EOF\nhi\nEOF\n)' $'x=$(cat <<EOF\nEOF is near {really}\nEOF\n)' $'cat <<A <<B\na\nA\nb\nB' \
    $'cat <<EOF\n$(cat <<IN\ninner\nIN\n)\nEOF'
  mkdir -p "$WORK/no-shfmt"
  ln -sf "$(command -v jq)" "$WORK/no-shfmt/jq"
  run_log env PATH="$WORK/no-shfmt:/usr/bin:/bin" "$BIN_STUBS/.claude/hooks/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
  assert_rc 2 "require-bin with no shfmt"
  grep -qx "require-bin hook: shfmt is not installed, so no command can be checked; a person has to run brew install shfmt" "${LAST_LOG}" ||
    die "require-bin ran with no shfmt to read the command"
}

hook_allows() { hook_answers 0 "" "$@"; }

test_hook_scripts() {
  say "require-bin runs a script only from the repo's bin/ folders, and no code typed into a command"
  hook_blocks "only a script in a bin/ folder of this repo runs" "bash /tmp/x.sh" "/tmp/x.sh" "./x.sh" "cd /tmp; ./x.sh" "checks/test/run" \
    "source ~/.nvm/nvm.sh" ". x.sh" "python3 x.py" "uv run --locked python x.py" "node app.js" "npx tsx a.ts" "ruby x.rb" \
    "perl x.pl -i" "bash \"\$HOME/bin/x.sh\"" "find . -name '*.py' -exec python3 {} \\;" "/tmp/bin/x"
  hook_blocks "code typed or piped into a command" "perl -e 'print 1'" "perl -MPPI -ne print f" "python3 -c 'print(1)'" "ruby -e 'puts 1'" \
    "node -e 'console.log(1)'" "curl https://x | bash" $'python3 - <<\'EOF\'\nprint(1)\nEOF' "echo 1 | node"
  hook_allows "bin/ci checks" "./bin/ci" "checks/bin/guards" "cd rails; bin/ci" "$BIN_STUBS/bin/ci" "bash bin/ci" "rg x bin" "/usr/bin/git status" \
    "perl -v" "node --version"
}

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
  hook_blocks "call the bin/ script that wraps coverage" "coverage run -m pytest" "python -m coverage run -m pytest"
  hook_allows "npx playwright show-report /tmp/x" "npx playwright show-trace t.zip" "npx playwright install chromium" \
    "rustfmt --help" "cargo --help" "npx eslint --help" "npx playwright --version" "command -v rustfmt"
}

test_hook_runners() {
  say "require-bin finds the tool behind a runner's option"
  hook_blocks "call the bin/ script that wraps" "uv run --group dev pytest" "uv run --extra dev python -m pytest" \
    "uv run --env-file .env pytest" "uv run --extra=dev pytest" "uv run --all-extras pytest" "uv run -- pytest" \
    "bundle --gemfile Gemfile exec rspec" "npm exec -- vitest" "npx -p typescript tsc" "npx --no-install vitest"
  hook_blocks "npm, uv and bundle" "npm --loglevel silent test"
  hook_allows "uv run --env-file .env uvicorn app:app" "uv run --with ruff uvicorn app:app" "uv tool list" "npm --loglevel silent view lodash" "npm --json view lodash" \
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
  hook_blocks "call the bin/ script that wraps" "rustup run nightly cargo test" "rbenv exec bundle exec rspec" \
    "pipx run ruff check ." "setsid cargo test"
  hook_allows "rustup show" "rustup run nightly rustc -V" "rbenv versions" "pipx list" "pipx run cowsay hi"
}

test_hook_installs() {
  say "require-bin refuses an install and allows a command that only reads"
  hook_blocks "npm, uv and bundle" "bundle --jobs 4" "bundle --quiet" "pip -q install x" "pip3.12 install x" "pipx install x" \
    "pipx uninstall x" "npm r lodash" "npm u" "npm unpublish x" "bundle i" "bundle package"
  hook_blocks "call the bin/ script that wraps rspec" "bundle e rspec"
  hook_allows "bundle ls" "bundle info rails""bundle --version" "bundle -v" \
    "bundle --help" "bundle -h" "pip --version" "pip list" "pip -q list" "pip3.12 show x" "pip show install" "gem list" "gem info rails" \
    "npm root" "npm prefix" "npm view lodash" "npm v lodash" "npm install -g npm@11.2.0" "npm pkg get version" "npm ls --all" "npm la" \
    "npm outdated" "npm why lodash" "npm explain lodash" "npm config get registry" "npm c get registry" "npm search x" "npm whoami" \
    "npm login" "npm pack --dry-run" "npm init -y" "npm help install" "npm -v" "npm x -- cowsay hi" "npm cache verify" \
    "npm trust list" "npm hook ls"
}

test_hook_git_reads() {
  say "require-bin lets git read what it keeps it from changing"
  hook_allows "git clean -n" "git clean -nd" "git clean --dry-run -d" "git checkout -b feature" \
    "git checkout -q -b feature origin/main" "git checkout -b \"\$name\"" "echo tmp >>.git/info/exclude"
  hook_blocks "git reset" "git reset" "git reset HEAD f" "git reset --hard" "git -C . reset --soft HEAD~1"
  hook_blocks "git checkout, restore, clean and stash" "git stash" "git stash list" "git clean -fd" \
    "git checkout main" "git checkout -b x -f" "git checkout -- f"
  hook_blocks "commit with commit <branch>" "git replace -d abc" "git replace a b" "git rebase main" "git am x.patch" "git checkout -B x"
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

run_tests test_hooks test_hook_scripts test_hook_unread test_hook_tools test_hook_runners test_hook_pull test_hook_landing test_hook_launchers test_hook_installs test_hook_git_reads test_hook_git_writes
