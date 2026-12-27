#!/usr/bin/env bash

HOOK_AT_ONCE=8

hook_answer() {
  local rc=0
  jq -n --arg c "$2" "{tool_input:{command:\$c}}" |
    "$BIN_STUBS/.claude/hooks/require-bin" >"$1.out" 2>&1 || rc=$?
  printf '%s\n' "$rc" >"$1.rc"
}

hook_answers() {
  local want="$1" says="$2" dir cmd rc i=0
  shift 2
  dir="$(mktemp -d "$WORK/answers.XXXXXX")"
  for cmd in "$@"; do
    hook_answer "$dir/$i" "$cmd" &
    i=$((i + 1))
    [ $((i % HOOK_AT_ONCE)) -ne 0 ] || wait
  done
  wait
  i=0
  for cmd in "$@"; do
    LAST_LOG="$dir/$i.out"
    rc="$(cat "$dir/$i.rc")"
    [ "$rc" -eq "$want" ] || die "exit $rc, expected $want — require-bin on: $cmd"
    [ -z "$says" ] || grep -qF "$says" "$LAST_LOG" || die "require-bin did not say \"$says\" for: $cmd"
    i=$((i + 1))
  done
}

hook_allows() { hook_answers 0 "" "$@"; }

hook_blocks() { hook_answers 2 "Blocked: $1" "${@:2}"; }

test_hook_parts() {
  say "require-bin refuses every command when its own part is missing"
  local dir="$WORK/partless" part
  mkdir -p "$dir/lib"
  cp "$BIN_STUBS/.claude/hooks/require-bin" "$dir/require-bin"
  for part in "$BIN_STUBS"/.claude/hooks/lib/*.pl; do
    cp "$BIN_STUBS"/.claude/hooks/lib/*.pl "$dir/lib/"
    run_log "$dir/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
    assert_rc 0 "require-bin beside its parts"
    rm "$dir/lib/${part##*/}"
    run_log "$dir/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
    assert_rc 2 "require-bin without lib/${part##*/}"
    grep -qx "require-bin hook: could not check the command" "${LAST_LOG}" || die "require-bin did not say it could not check"
  done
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
