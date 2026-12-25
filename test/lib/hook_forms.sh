#!/usr/bin/env bash

HOOK_AT_ONCE=8

hook_answer() {
  local rc=0
  jq -n --arg c "$2" "{tool_input:{command:\$c}}" |
    "$HERE/../.claude/hooks/require-bin" >"$1.out" 2>&1 || rc=$?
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
  cp "$HERE/../.claude/hooks/require-bin" "$dir/require-bin"
  for part in "$HERE"/../.claude/hooks/lib/*.pl; do
    cp "$HERE"/../.claude/hooks/lib/*.pl "$dir/lib/"
    run_log "$dir/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
    assert_rc 0 "require-bin beside its parts"
    rm "$dir/lib/${part##*/}"
    run_log "$dir/require-bin" < <(printf '{"tool_input":{"command":"ls"}}\n')
    assert_rc 2 "require-bin without lib/${part##*/}"
    grep -qx "require-bin hook: could not check the command" "${LAST_LOG}" || die "require-bin did not say it could not check"
  done
}

test_hook_assignments() {
  say "require-bin reads past a setting that holds a variable to the command it is for"
  hook_blocks "call the bin/ script that wraps cargo" "env CARGO_TARGET_DIR=\"\$HOME/target\" cargo test" \
    "sudo TMPDIR=\"\$PWD/tmp\" cargo test" "timeout 5 env A=\"\$x/y\" cargo test" "env A=\"\$x\" cargo test"
  hook_blocks "commit with bin/commit" "env TMPDIR=\"\$PWD/tmp\" git commit -m x"
  hook_blocks "CI and FLOW_CHECKED_APP" "env CI=\"\$X/1\" bin/ci"
  hook_blocks "a git push argument" "env GIT_DIR=\"\$PWD/x\" git push origin main"
  hook_blocks "a command whose name or options" "env \"\$x\"=1 cargo test" "env FOO=\$BAR cargo test"
  hook_allows "env FOO=\"\$BAR\" bin/test src/add.ts" "env PATH=\"\$HOME/bin:\$PATH\" bin/ci --changed" \
    "env -i HOME=\"\$HOME\" ls" "env A=\"\$x\" B=\"\$y/z\" ls -la" "env \"FOO=\$BAR\" ls"
}

test_hook_subscripts() {
  say "require-bin refuses brackets round code only where bash would run it"
  hook_blocks "an array subscript holding" "set -- 'a[\$(cargo test)]'; echo \$((\$1))" \
    "read -r y <<<'a[\$(cargo test)]'; echo \$((y))" "f() { echo \$((\$1)); }; f 'a[\$(cargo test)]'" \
    "f 'a[\$(cargo test)]'; f() { echo \$((\$1)); }" "bash -c 'echo \$((\$1))' _ 'a[\$(cargo test)]'" \
    "x=\$(echo 'a[\$(cargo test)]'); echo \$((x))" "x=\$(printf '%s' 'a[\$(cargo test)]'); echo \$((x))" \
    "x='[\`a\`](b) a[\$(cargo test)]'; echo \$((x))" \
    "x='a[\$(cargo test)]'; echo \$((x))" "x='a[\$(cargo test)]'; [[ \$x -eq 1 ]]" "x='a[\$(cargo test)]'; echo \${!x}" \
    "declare -i y; x='a[\$(cargo test)]'; y=x" "x='a[\$(cargo test)]'; unset \"\$x\"" "test -v 'a[\$(id)]'" "[ -v 'a[\$(id)]' ]" \
    "unset 'a[\$(id)]'" "printf -v 'a[\$(id)]' x" "declare 'a[\$(id)]=1'" "read 'a[\$(id)]'" "wait -p 'a[\$(id)]'"
  hook_blocks "the hook could not read" "let 'a[\$(id)]=1'"
  hook_allows "gh pr comment 5 --body 'See [\`bin/ci\`](docs/ci.md) for the fix'" "gh pr create --body 'Fixes [\`foo\`](https://x/y)'" \
    "grep -nE '[^\`]+' README.md" "bin/scan grep '[^\`]*' ." "bin/scan refs '[\`x\`]'" "sed -n '/[\`]/p' f" \
    "awk '{ seen[\$(NF-1)]++ } END { print length(seen) }' f" "node -e 'const a = \`[\${x}]\`; console.log(a)'" \
    "python3 -c 'print(\"[\`x\`]\")'" "link='[\`x\`](y)'" "printf '%s\\n' '[\`x\`](y)' >notes.md" "echo 'see [\`x\`]' >>notes.md" \
    "if grep -q '[\`]' f; then echo yes; fi" "sudo grep '[^\`]' f" "bin/commit --no-push x /tmp/m '[\`x\`]'" \
    "body='[\`x\`](y)'; [ -n \"\$body\" ]; gh pr comment 5 --body \"\$body\"" "body='[\`x\`]'; echo \"\${body:0:50}\"" \
    "export BODY='[\`x\`]'; [[ \$BODY == '[\`x\`]' ]]" "n=1; while ((n < 3)); do n=\$((n + 1)); done; grep '[\`]' f" \
    "bash -c 'echo \"[\$(date)]\" >>log; n=\$((n + 1))'" "body='[\`x\`]'; wait \"\$pid\"" \
    "gh pr comment 1 --body \"\$(printf 'Done in [\`abc\`](u)\\n')\"; n=1; [[ \$n -gt 1 ]]" \
    "body=\$(printf '%s' 'See [\`a\`](b)'); n=\$((n + 1))" \
    "n=\$(grep -c 'a[\$(' f); echo \$((n + 1))" "n=\$(echo 'a[1]'); echo \$((n + 1))"
}

test_hook_find() {
  say "require-bin lets find start from a path that holds a variable, a tilde or a glob"
  local start
  for start in '~'/code"\"\$HOME/code\"" "./\"\$dir\"" "\"\$dir/src\"" "src/*.ts" "packages/{a,b}" "\"\$HOME/a\" src/*.ts"; do
    hook_allows "find $start -name x" "find $start -name x -exec grep -l y {} \\;" "find $start -type f -exec grep -l y {} +"
    hook_blocks "call the bin/ script that wraps cargo" "find $start -exec cargo test \\;"
  done
  hook_blocks "a command whose name or options" "find src/\$x cargo test \\;" "find {src,-exec,cargo,test} \\;" \
    "find [-]exec cargo test \\;" "find ~/code \$e cargo test \\;" "find \"\$HOME/code\" \"\$e\" cargo test \\;" \
    "find \"\$dir\" -exec grep x {} \\;" "find ~\$x cargo test \\;"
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
  hook_blocks "call the bin/ script that wraps rustfmt" "rustfmt src/main.rs" "rustfmt --check src/main.rs" "rustfmt --check --help"
  hook_blocks "call the bin/ script that wraps cargo-" "cargo-fmt" "cargo-clippy clippy" "cargo-llvm-cov llvm-cov"
  hook_blocks "call the bin/ script that wraps node --test" "node --test" "node --test tests/add.test.js" "node --test-reporter spec --test" "node --test-name-pattern x --test""node --import tsx --test a.ts" \
    "npx node --test" "yarn node --test" "npx tsx --test src/a.test.ts" "pnpm exec tsx --tsconfig t.json --test a.ts" "tsx --test a.ts"
  hook_allows "npx tsx a.ts --test" "npx node a.js --test" "yarn node a.js" "npx tsx watch a.ts" "npx tsx \"\$f\""
  hook_blocks "call the bin/ script that wraps coverage" "coverage run -m pytest" "python -m coverage run -m pytest" "coverage erase" \
    "echo run | xargs coverage"
  hook_blocks "a command whose name or options" "npx playwright \$verb" "node_modules/.bin/playwright {test,a}"
  hook_allows "npx playwright show-report /tmp/x" "npx playwright show-trace t.zip" "npx playwright install chromium" \
    "coverage report" "coverage report -m --skip-covered" "uv run coverage report" "python -m coverage report" "rustfmt --help" \
    "cargo --help" "npx eslint --help" "npx playwright --version""bin/rails zeitwerk:other" "node app.js --test" "command -v rustfmt"
}

test_hook_runners() {
  say "require-bin finds the tool behind a runner's option, known or not"
  hook_blocks "call the bin/ script that wraps" "uv run --extra dev pytest" "uv run --group dev pytest" \
    "uv run --extra dev python -m pytest" "uv run --extra dev mypy src" "uv run --group dev ruff check ." \
    "uv run --env-file .env pytest" "uv run --with-requirements r.txt pytest" "uv run --index https://x pytest" \
    "uv run --python-platform linux pytest" "uv run --extra=dev pytest" "uv run --all-extras pytest" "uv run -- pytest" \
    "uv run --isolated -p3.12 pytest" "uv tool run ruff check ." "uv tool --offline run --from ruff ruff check ." \
    "uvx -c constraints.txt ruff check ." "uvx --with-editable . ruff check" "bundle exec --gemfile Gemfile rspec" \
    "bundle --gemfile Gemfile exec rspec" "npm exec --include dev -- vitest" "npx --include dev vitest" "npx -p typescript tsc" \
    "pnpm --loglevel warn exec vitest" "pnpm -w exec vitest" "yarn --mutex network exec vitest" \
    "uv run --option-of-tomorrow x pytest" "uv run --option-of-tomorrow pytest" "npx --option-of-tomorrow x vitest" \
    "pnpm --no-color exec vitest" "uv run --no-extra dev pytest" "npx --no-install vitest"
  hook_blocks "npm, pnpm, yarn, uv and bundle" "pnpm -w test" "npm --loglevel silent test"
  hook_blocks "call the bin/ script that wraps" "uv run bash -c 'pytest'" "bundle exec sh -c 'rspec'" "uv run env A=1 pytest" \
    "uv run timeout 60 pytest" "npx env A=\"\$x\" vitest"
  hook_blocks "commit with bin/commit" "uv run bash -c 'git commit -m x'"
  hook_allows "uv run bash x.sh" "uv run bash -c 'ls'" "bundle exec env A=1 ruby x.rb" "uv run bash <<<'ls'"
  hook_allows "uv run --extra dev python x.py" "uv run --env-file .env uvicorn app:app" "uv run --locked python x.py" \
    "uv run --with ruff python x.py" "uv run --option-of-tomorrow x python x.py" "uv tool list" "uv tool run cowsay hi" \
    "npm --loglevel silent view lodash" "npm --json view lodash" "yarn --cwd web --json why lodash" "bundle --gemfile Gemfile list" \
    "pnpm --no-color why vitest" "pnpm --no-color list eslint" "yarn --no-color why jest" "pnpm --no-proxy x list" \
    "pnpm -r --filter web list" "npx --package cowsay cowsay hi" "xcrun --sdk macosx --show-sdk-path"
}

test_hook_questions() {
  say "require-bin lets a tool be asked its version and a script be checked for syntax"
  hook_allows "xcodebuild -version | awk 'NR == 1 { print \$2 }' > .xcode-version" "cargo --version" "swift -version" \
    "ruff --version" "shellcheck --version" "bundle exec rubocop --version" "npx tsc --version" "python -m pytest --version" \
    "node node_modules/.bin/eslint --version" "bash --version" "zsh --version" "bash -n bin/ci" \
    "for f in bin/*; do bash -n \"\$f\"; done" "find bin -type f -exec bash -n {} \\;" "ls bin | xargs bash -n" \
    "ls bin | xargs -I{} bash -n {}" "for f in lib/*.js; do node --check \"\$f\"; done" "ls lib | xargs ruby -c" \
    "for f in lib/*.rb; do ruby -wc \"\$f\"; done"
  hook_blocks "call the bin/ script that wraps" "cargo test --version" "echo test | xargs cargo --version" "xcodebuild -showsdks" \
    "ruff -version" "cargo --version test" "bash -nc 'cargo test'" "python -m pytest --version tests"
  hook_blocks "a command whose name or options" "for f in bin/*; do bash \"\$f\"; done" "bash -n +n \"\$f\"" "bash -n \$f" \
    "find bin -type f -exec bash {} \\;" "node --check -r ./p.js \"\$f\"" "node --check \$f" "ruby -c \$f" "ruby -c -W \"\$f\""
  hook_blocks "a shell that reads its script" "echo x | bash -ns" "echo x | bash"
}

test_hook_pull() {
  say "require-bin refuses a pull that rebases and a pull or merge that stashes"
  hook_blocks "git pull --rebase rewrites the branch's commits; pull without --rebase, or run git merge main." "git pull --rebase" "git pull -r origin main" "git pull --rebase=interactive" "git pull --reb" \
    "git pull -vr" "git pull --no-rebase --rebase" "git pull --rebase=false -r" "git pull --rebase --autostash origin main"
  hook_blocks "git checkout, restore, clean and stash" "git merge --autostash main" "git pull --autostash" "git pull --auto origin main"
  hook_allows "git pull" "git pull --ff-only" "git pull --rebase=false" "git pull --rebase=0" "git pull --no-rebase" "git pull -rfalse" \
    "git pull --rebase --no-rebase" "git pull --recurse-submodules" "git pull origin main" "git pull -srecursive" \
    "git pull -Xrenormalize" "git pull -s recursive origin main" "git pull --all" "git pull --no-autostash" "git merge --no-autostash main"
}

test_hook_landing() {
  say "require-bin refuses a pull or a fed merge that would land a branch on main"
  local main branch
  main="$(mktemp -d "$WORK/landing.XXXXXX")"
  branch="$(mktemp -d "$WORK/landing.XXXXXX")"
  git init -q -b main "$main"
  git init -q -b work "$branch"
  hook_blocks "git merge takes only main" "cd $main; git pull origin work" "cd $main && git pull --ff-only origin work" \
    "git -C $main pull origin work" "cd $main; git pull origin main work" "cd $main; git switch main; git pull origin work" \
    "cd $main; gh pr view 12; git pull origin work" "cd $main; git fetch; git pull origin work" "cd $main; ls | xargs git pull origin" "cd $main; cd .; git pull --depth 1 origin work" "cd $branch; git pull ./ x" \
    "git pull . x" "git pull .// x" "cd $main; git switch -q main; git pull origin work" "cd $main; git switch --quiet main; git pull origin work" \
    "cd $branch; git switch main; git pull origin work" "cd $main; git switch work; git switch main; git pull origin work" \
    "git -C $main switch -q main; git -C $main pull origin work"
  hook_allows "cd $main; git switch -q work; git pull origin work" "cd $main; git switch main; cd $branch; git pull origin work" \
    "cd $branch; git -C $main switch main; git pull origin work" "cd $main; git switch -q main; git pull origin main" \
    "cd $main; git switch -q --detach main; git pull origin work" "cd $main; git pull origin main" "cd $main; git pull" "cd $main; git pull --depth 1 -X ours origin main" \
    "cd $main; git pull origin refs/heads/main" "cd $main; git pull origin main:refs/remotes/origin/main" "cd $branch; git pull origin work" \
    "git -C $branch pull origin other" "cd $main; cd $branch; git pull origin work" "(cd $main; ls); cd $branch; git pull origin work" \
    "cd $main; cd \"\$x\"; git pull origin work" "cd $main; git -C \"\$x\" pull origin work" "echo origin | xargs git pull" \
    "cd $main; git switch work; git pull origin work" "cd $main && git switch -c work && git pull origin work" \
    "cd $main; git switch -c work main; git pull origin work" "cd $main; git checkout -b work; git pull origin work" \
    "cd $main; gh pr checkout 12; git pull origin work" "cd $main; gh -R a/b pr checkout 12; git pull origin work" \
    "cd $main; (git switch work); git pull origin work" "cd $main; bash -c 'git switch work'; git pull origin work" \
    "cd $main; b=main; git pull origin \$b" "cd $main; git pull origin \"\$b\""
  hook_blocks "a command whose name or options" "ls | xargs git merge" "ls | xargs git merge main" "ls | xargs -I{} git merge {}"
  hook_blocks "commit with bin/commit" "git push ./ x:main" "git fetch ./ x:main"
  hook_allows "ls | xargs git add" "git fetch ../other x" "git branch -D x" "git rm -f x" "git apply -R x.patch"
}

test_hook_folder() {
  say "require-bin reads a path from the folder the command has moved to"
  hook_blocks "writing into .git/" "cd .git; echo x > config" "cd .git && cp /tmp/x config" "cd .git/hooks; cd ..; cp /tmp/x config" \
    "cd .git; cp /tmp/config ." "cd \"\$ROOT/.git\"; echo x >config" "bash -c 'cd .git; echo x >config'" "pushd .git; rm hooks/pre-commit" \
    "cd .git; echo x | tee hooks/pre-commit" "(cd .git; mv /tmp/x hooks/x)"
  hook_allows "cd .git; ls" "cd .git; cat config 2>&1 2>/dev/null" "cd .git; ls >&2" "cd .git; cat config >/tmp/x" "(cd .git; ls); echo x > config" \
    "cd .git/hooks; cd ../..; echo x > config" "cd .git; cd /tmp; echo x > config" "cd .git; cd -; echo x > config" \
    "cd .git; cp config /tmp/x" "cd .git; rm index.lock" "cd .git; echo x >> info/exclude" "cd .github; echo x > config" \
    "x=\"\$(cd .git; pwd)\"; echo x > config" "f() { cd .git; ls; }; echo x > config"
}

test_hook_node() {
  say "require-bin lets node evaluate code that holds a variable"
  hook_allows "node -e \"console.log('\$x')\"" "node -p \"process.env.\$name\"" "node -e \"\$(cat x.js)\"" \
    "node --input-type=module -e \"console.log('\$x')\"" "node -r ./x.js -e \"\$x\"" "node -pe \"\$x\"" "node --print \"\$x\"" \
    "node --eval \"\$x\" a.js"
  hook_blocks "call the bin/ script that wraps eslint" "node node_modules/.bin/eslint -e" "node eslint.js -e"
  hook_blocks "a command whose name or options" "node \"\$x\"" "node \$x -e 1"
  hook_blocks "npm, pnpm, yarn, uv and bundle" "node --run test -e 1"
}

test_hook_env() {
  say "require-bin refuses ENV only beside the interactive shell that would run it"
  hook_allows "ENV=staging ./deploy.sh" "export ENV=test" "env ENV=test bin/test a" "read -r ENV <<<x" ": \${ENV:=dev}" \
    "for ENV in a b; do ./deploy.sh \"\$ENV\"; done" "sh -ic 'echo hi'" "ENV=test bash -c 'echo hi'"
  hook_blocks "PS4, BASH_ENV" "export ENV=f; sh -ic :" "ENV=f sh -ic :" "env ENV=f sh -ic :" "sh -ic :; ENV=f sh -c :" \
    "ENV=f bash --posix -i -c :" "BASH_ENV=f bash -c :" "export BASH_ENV=f"
}

test_hook_launchers() {
  say "require-bin finds the tool behind a program that launches another"
  hook_blocks "call the bin/ script that wraps" "gtimeout 60 cargo test" "gxargs cargo test" "genv A=1 cargo test" \
    "gfind . -name x -exec cargo test \\;" "rustup run nightly cargo test" "rustup run --install nightly cargo test" \
    "mise exec -- cargo test" "mise x -- cargo test" "mise exec node@20 -- npx eslint ." "mise x cargo test" "mise exec -c 'cargo test'" \
    "rbenv exec bundle exec rspec" "poetry run pytest" "poetry -C web run python -m pytest" "pipx run ruff check ." \
    "pipx run --spec ruff==0.4 ruff check ." "pipx run ruff==0.4 check ." "setsid cargo test" "setsid -w cargo test" \
    "watch cargo test" "watch 'cargo test'" "watch -n 5 cargo test \"\$x\"" "watch -x cargo test" "watch -n5 'ls; cargo test'" \
    "parallel cargo test ::: a b" "parallel -j 4 'cargo test {}' ::: a" "parallel ::: 'cargo test' ls" "fd -e rs -x cargo test" \
    "fd . src --exec-batch cargo test"
  hook_allows "watch -n 5 \"gh pr checks \$pr\"" "watch \"ls \$dir\"" "ls | parallel \"gzip \$opts {}\"" "watch \"\$HOME/bin/x.sh\"" \
    "watch \"git -C \$d status\"" "ls | xargs -I% watch \"ls %\"" "mise exec -c \"node \$HOME/x.js\"" \
    "watch \"find \\\"\$d\\\" -name x\"" "watch \"\\\"\$d/run.sh\\\" a\"" "watch \"grep 'a \$x' f\""
  hook_blocks "call the bin/ script that wraps cargo" "watch \"cargo test \$x\"" "watch \"cd \$d; cargo test\"" "parallel \"cargo \$x {}\" ::: a"
  hook_blocks "a command whose name or options" "watch \"\$cmd\"" "watch \"\$cmd test\"" "watch \"git \$x\"" "parallel \"\$cmd {}\" ::: a" \
    "ls | xargs -I% watch %" "watch {cargo,test}"
  hook_blocks "commit with bin/commit" "gtimeout 60 git commit -m x"
  hook_blocks "bin/ci --force and --clean" "gtimeout 60 bin/ci --force"
  hook_allows "gtimeout 60 bin/test a" "watch -n 5 git status" "watch ls \"\$dir\"" "watch 'ls | wc -l'" "rustup show" "rustup run nightly rustc -V" \
    "mise ls" "mise install" "mise exec node@20 -- node app.js" "rbenv versions" "poetry show" "pipx list" "pipx run cowsay hi" \
    "gawk '{ print }' f" "gsed -n 1p f" "ggrep x f" "gfind . -name x" "parallel gzip ::: *.log" "parallel -j4 grep x ::: a b" \
    "fd -e rb -x ruby -c" "fd -e md" "fd . -x grep -l x {}" \
    "fd -e py -x python3 {}" "fd -e py -x python3 -u {} --all" "find . -name '*.py' -exec python3 {} \\;"
  hook_blocks "a command whose name or options" "fd -e sh -x bash {}" "fd . -x {}" "fd . -x python3 {/}" "ls | xargs -I{} python3 {}"
}

test_hook_ruby() {
  say "require-bin lets ruby run a script whose path holds a variable or a tilde"
  hook_allows "ruby ~/x.rb" "ruby \"\$HOME/x.rb\"" "ruby -w \"\$HOME/x.rb\" a" "ruby -I lib \"\$dir/x.rb\""
  hook_blocks "call the bin/ script that wraps rails test" "ruby \"\$HOME/test/user_test.rb\"" "ruby \"\$HOME/bin/rails\" test"
  hook_blocks "a command whose name or options" "ruby \"\$x\"" "ruby \$x/y.rb" "ruby -\"\$x/y.rb\""
}

test_hook_pager() {
  say "require-bin lets git's pager be turned off, and only off"
  hook_allows "GIT_PAGER=cat git log -3" "GIT_PAGER= git log" "GIT_PAGER='' git log" "env GIT_PAGER=cat git log" \
    "export GIT_PAGER=cat" "export 'GIT_PAGER=cat'" "git -c core.pager=cat log -3" "git -c core.pager= log" \
    "git -c pager.log=false log" "git -c pager.log=cat log"
  hook_blocks "this git setting or variable" "GIT_PAGER='cargo test' git log" "GIT_PAGER=\"\$x\" git log" \
    "git -c pager.log='cargo test' log" "git -c core.pager=less log" "git -c core.pager log" "env GIT_PAGER=\"\$x\" git log" \
    "GIT_PAGER+=cat git log" "env GIT_PAGER+=cat git log" "GIT_PAGER=(less); git log" "export GIT_PAGER" "GIT_PAGER=false git log" \
    "read -r GIT_PAGER <<<x" "GIT_EDITOR=cat git log" "git config core.pager 'cargo test'"
}

test_hook_installs() {
  say "require-bin refuses an install however its options and its verb are written"
  hook_blocks "npm, pnpm, yarn, uv and bundle" "yarn --frozen-lockfile" "yarn --immutable" "yarn --silent" "yarn --cwd web" \
    "bundle --jobs 4" "bundle --path vendor" "bundle --quiet" "pip -q install x" "pip --log f install x" "pip3.12 install x" \
    "python3 -m pip -q install x" "python3 -m pip3.12 install x" "gem -q install rails" "gem -C web install rails" "gem i rails" \
    "pipx install x" "pipx inject x y" "pipx upgrade-all" "pipx uninstall x" "pipx reinstall x" "gem inst rails""gem unin rails" "npm r lodash" "npm inst lodash" "npm instal lodash" "npm isntall lodash" "npm u" "npm udpate" \
    "npm unpublish x" "npm explore lodash -- npm test" "corepack yarn@1.22.0 install" "npx npm@11 test" \
    "bundle i" "bundle pack" "bundle package" "bundle inst" "bundle upd" "bundle --verbose i" "bundle pac"
  hook_blocks "call the bin/ script that wraps rspec" "bundle e rspec" "bundle ex rspec" "bundle exe rspec" "bundle ex -- rspec"
  hook_allows "bundle c" "bundle ls" "bundle info rails" "bundle in rails" "bundle e ruby -e 1" "bundle exe rails routes" "bundle outd"
  hook_allows "yarn --version" "yarn -v" "yarn --help" "yarn -h" "yarn --cwd web --version" "bundle --version" "bundle -v" \
    "bundle --help" "bundle -h" "pip --version" "pip list" "pip -q list" "pip3.12 show x" "pip show install" "gem list" "gem info rails" \
    "npm root" "npm prefix" "npm view lodash" "npm v lodash" "npm install -g npm@11.2.0" "npm pkg get version" "npm ls --all" "npm la" \
    "npm outdated" "npm why lodash" "npm explain lodash" "npm config get registry" "npm c get registry" "npm search x" "npm whoami" \
    "npm login" "npm pack --dry-run" "npm init -y" "npm help install" "npm -v" "npm x -- cowsay hi" "npm cache verify" \
    "npm trust list" "npm hook ls"
}

test_hook_git_reads() {
  say "require-bin lets git and gh read what it keeps them from changing"
  hook_allows "git stash list" "git stash show -p" "git clean -n" "git clean -nd" "git clean --dry-run -d" "git checkout -b feature" \
    "git checkout -q -b feature origin/main" "git checkout -b \"\$name\"" "git rebase --show-current-patch" \
    "git am --show-current-patch" "git am --show-current-patch=diff" "git replace" "git replace -l" "git replace --list 'v*'" \
    "echo tmp >>.git/info/exclude" "echo tmp >>\"\$root/.git/info/exclude\"" \
    "gh api repos/o/r/git/refs -f ref=refs/heads/x -f sha=abc" "gh api -X POST repos/o/r/git/refs -f ref=refs/heads/x -f sha=abc" \
    "gh api -X GET repos/o/r/git/refs/heads" "gh api repos/o/r/git/refs/heads"
  hook_blocks "git reset" "git reset" "git reset HEAD f" "git reset --hard" "git -C . reset --soft HEAD~1"
  hook_blocks "git checkout, restore, clean and stash" "git stash" "git stash drop" "git stash push" "git clean -fd" "git clean -fd -e -n" \
    "git clean -fd -e--dry-run" "git clean -fd -- -n" "git clean -n --no-dry-run -f" "git checkout main" "git checkout -b x -f" \
    "git checkout -b x -- f" "git checkout -b x \"\$start\"" "git checkout -- f"
  hook_blocks "commit with bin/commit" "git replace -d abc" "git replace a b" "git rebase main" "git am x.patch" \
    "git rebase --show-current-patch main" "git stash store abc" "git checkout -B x"
  hook_blocks "writing into .git/" "echo x >.git/info/exclude" "echo x >>.git/info/attributes" "echo x >>.git/config" \
    "echo x >>.git/info/exclude/../../config"
  hook_blocks "a force push" "gh api -X PATCH repos/o/r/git/refs/heads/x -f sha=abc" "gh api --method=PATCH repos/o/r/git/refs/heads/x -f sha=a" \
    "gh api -XDELETE repos/o/r/git/refs/heads/x" "gh api repos/o/r/git/refs/heads/x -f sha=abc -F force=true" \
    "gh api repos/o/r/git/refs/heads/x --input b.json" "gh api -X \"\$m\" repos/o/r/git/refs/heads/x"
}

test_hook_git_writes() {
  say "require-bin refuses a forced fetch into a local branch and a copy into .git/"
  hook_blocks "a forced fetch" "git fetch origin +main:main" "git fetch --force origin main:main" "git fetch -f origin main:main" \
    "git fetch origin main:main --force" "git pull origin +main:main" "git pull --force origin main:main" \
    "git fetch origin '+refs/heads/*:refs/heads/*'" "git fetch origin +abc:heads/main"
  hook_blocks "writing into .git/" "cp x .git/hooks/pre-commit" "cp x .git/config" "cp -t .git/hooks pre-commit" \
    "cp --target-directory=.git/hooks x" "cp x \"\$(git rev-parse --show-toplevel)/.git/hooks/pre-commit\"" "cp config .git/" \
    "mv .git/hooks/pre-commit /tmp/x" "mv x .git/config" "echo x | tee .git/config" "echo x | tee -a /tmp/a .git/hooks/x" \
    "ln -s ../../x .git/hooks/pre-commit" "install -m 755 x .git/hooks/pre-commit" "dd if=x of=.git/config" \
    "gcp x .git/config" "gmv x .git/config" "gln -s x .git/hooks/x" "echo x | gtee .git/config" "grm -rf .git/hooks" \
    "rsync x .git/hooks/pre-commit" "rm .git/hooks/pre-commit" "rm -rf .git/ci-*" "sudo cp x .git/config" \
    "find . -name x -exec cp {} .git/hooks/ \\;" "rsync -a h/ .git/hooks/ --exclude x" "rsync -ave ssh h/ .git/hooks" \
    "rsync -t x .git/config" "rsync -a --delete h/ .git/hooks -- "
  hook_allows "rsync -a src/ dst/ --exclude .git/hooks" "rsync -avz ./ host:/srv --exclude '.git/*'" "rsync -t .git/config /tmp/x" \
    "rsync -a ./ /tmp/x -f '- .git/hooks'" "rsync -a ./ /tmp/x --exclude-from .git/config" \
    "rm -f .git/*.lock" "rm -f \"\$root\"/.git/*.lock" "cp .git/config{,.bak}" "rm -f .git/{index,HEAD}.lock" "rm .git/config.ba?"
  hook_blocks "writing into .git/" "rm -f .git/*" "rm -f \"\$root\"/.git/*" "rm -rf .git/c*" "rm -rf .git/ci-pass??" "rm -rf .git/[h]ooks" \
    "rm -rf .git/{ci-passes,x}" "rm -rf .git/{ci-*,x}" "rm .git/h*/pre-commit" "cp .git/config{.bak,}" "mv .git/config{,.bak}" \
    "tee .git/{a,config}"
  hook_allows "cp .git/config /tmp/config.bak" "cp -r .git/hooks /tmp/hooks" "rsync -a .git/ /tmp/git" "dd if=.git/config of=/tmp/c" \
    "cat .git/config" "ls .git/hooks" "rm -rf /tmp/x" "cp x .github/config" "cp hooks/a .githooks/a" "mv a b" "tee /tmp/x" \
    "git fetch origin '+refs/heads/*:refs/remotes/origin/*'" "git fetch --force --tags origin" "git fetch origin main:main" \
    "git fetch --force git@github.com:o/r.git" "git fetch --force origin '+refs/tags/*:refs/tags/*'" "git fetch origin +main" \
    "git fetch --force origin main" "git pull origin main" "git fetch --no-force origin main:main"
}
