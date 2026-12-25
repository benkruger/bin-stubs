#!/usr/bin/env bash

plant() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "${@:2}" >"$1"
}

finds() {
  local tool="$1" file="$2" want="$3"
  assert_eq "$(perl "$BIN_STUBS/tests/lib/$tool.pl" "$file" | sed "s|^$file:||" | tr '\n' ' ')" "$want" "what $tool.pl finds in ${file##*/}"
}

test_time_limit_flags() {
  say "the guards find a time limit a test command sets, wherever a repo writes it, and no other command's"
  local dir="$WORK/limits"
  plant "$dir/package.json" '{ "scripts": {' '"unit": "vitest run",' '"test": "npm -w web run unit -- --timeout=5000",' \
    '"slow": "mocha -t 5000",' '"web": "yarn workspace web test --timeout 5000",' '"get": "curl --timeout 5 x"' '} }'
  finds timeout-flags "$dir/package.json" "3 4 5 "
  cat >"$dir/run.sh" <<'EOF'
#!/usr/bin/env bash
args=(--timeout 60)
pytest "${args[@]}"
PYTEST_ADDOPTS="--timeout=60" pytest
bash -c "vitest --timeout=5"
vitest $(echo --timeout=9)
tox -- --timeout=60
curl --timeout 5 x
EOF
  finds timeout-flags "$dir/run.sh" "2 4 5 6 7 "
  plant "$dir/broken.sh" 'if pytest --timeout=5'
  finds timeout-flags "$dir/broken.sh" "1 "
  plant "$dir/pyproject.toml" '[tool.pytest.ini_options]' 'addopts = ["-q", "--timeout=60"]' '[tool.poe.tasks]' \
    'unit = ["pytest", "--timeout=60"]' 'slow = "pytest --timeout=60"' 'get = "curl --timeout 5 x"'
  finds timeout-flags "$dir/pyproject.toml" "2 4 5 "
  cat >"$dir/tox.ini" <<'EOF'
[testenv]
commands = pytest --timeout=60 \
  tests
[pytest]
addopts = --timeout=60
EOF
  finds timeout-flags "$dir/tox.ini" "2 5 "
  plant "$dir/ci.yml" 'steps:' '  - run: pytest --timeout=60' '  - run: curl --timeout 5 x'
  finds timeout-flags "$dir/ci.yml" "2 "
}

test_comment_forms() {
  say "the guards tell a comment from a mark inside a string, a pattern, a tag or a sum"
  local dir="$WORK/comments"
  plant "$dir/a.js" "const a = \`x\\\`//y\`;" 'if (a) /[/]\/\/x/.test(a);' 'const b = 1; // real'
  finds comment-lines "$dir/a.js" "3 "
  plant "$dir/a.tsx" 'const a = <List<Map<string, () => number>> url="//x" />;' 'const b = 1; // real'
  finds comment-lines "$dir/a.tsx" "2 "
  plant "$dir/a.swift" 'let a = "x\n//y"' 'let b = 1 // real'
  finds comment-lines "$dir/a.swift" "2 "
  plant "$dir/a.py" 'width = 4' "a = f\"{width:{width}} # x\"" 'b = 1  # real'
  finds comment-lines "$dir/a.py" "3 "
  plant "$dir/a.ipynb" '{ "cells": [' '{ "cell_type": "code", "source": "a = 1\n# real" },' \
    '{ "cell_type": "code", "source": [' '"b = 2\n",' '"# real"' '] } ] }'
  finds comment-lines "$dir/a.ipynb" "2 5 "
  plant "$dir/a" '#!/bin/zsh' "a=\$(( (1 + 2) * 3 )); b=\"\$((16#ff)) \$(echo \"#x\")\"" 'c=1 # real'
  finds comment-lines "$dir/a" "3 "
}

test_sourced_names() {
  say "the guards follow a sourced file by name and say when a variable hides one"
  local dir="$WORK/sourced"
  plant "$dir/one.sh" 'ONE=1'
  plant "$dir/a.sh" '#!/usr/bin/env bash' '. ./one.sh'
  plant "$dir/b.sh" '#!/usr/bin/env bash' ". \"./\$NAME.sh\""
  assert_eq "$(cd "$dir" && perl "$BIN_STUBS/tests/lib/sourced-files.pl" 0 a.sh)" "one.sh" "the file a.sh sources"
  assert_eq "$(cd "$dir" && perl "$BIN_STUBS/tests/lib/sourced-files.pl" 0 b.sh)" "//unknown" "the file b.sh sources"
}

test_silencer_forms() {
  say "the guards read past quotes and braces to a hidden warning"
  local dir="$WORK/silencers" quiet=ignore level=allow
  plant "$dir/a.py" 'import warnings' 'width = 4' 'a = f"{width:{width}}"' "warnings.simplefilter(\"$quiet\")"
  finds python-silencers "$dir/a.py" "4 "
  plant "$dir/a.ipynb" '{ "cells": [{ "cell_type": "code", "source": [' '"import warnings\n",' "\"!echo it's\\n\"," \
    '"warnings.simplefilter(\"ignore\")"' '] }] }'
  finds python-silencers "$dir/a.ipynb" "4 "
  plant "$dir/a.rs" '#[doc = "a \"b\" ]"]' "#[$level(dead_code)]" 'fn a() {}'
  assert_eq "$(ATTRS="\\b$level\\b" perl "$BIN_STUBS/tests/lib/rust-quiet-attrs.pl" "$dir/a.rs")" "$dir/a.rs:2" \
    "what rust-quiet-attrs.pl finds past a quoted bracket"
}

test_js_call_forms() {
  say "the guards follow a test's own object through each common form of callback"
  local dir="$WORK/calls"
  plant "$dir/a.test.ts" 'import { test as base } from "@playwright/test";' 'const fixtures = {' \
    '  async page({ page }, use, testInfo) {' '    testInfo.setTimeout(600_000);' '    await use(page);' '  },' '};' \
    'export const test = base.extend(fixtures);' 'test.beforeEach(ctx => { ctx.skip(); });' \
    'test("b", ({ ...info }) => { info.skip(); });' 'test("c", () => {});'
  perl "$BIN_STUBS/tests/lib/js-test-calls.pl" "$dir/a.test.ts" >"$dir/found"
  assert_eq "$(grep -oE ':[0-9]+' "$dir/found" | sort -u | tr '\n' ' ')" ":10 :4 :9 " "the lines js-test-calls.pl finds"
}

toml_kinds() {
  perl -e 'require shift; print join(" ", map { "$_->{path}[0]=$_->{type}" } toml_file(shift)), "\n"' "$BIN_STUBS/bin/lib/toml.pl" "$1"
}

test_toml_forms() {
  say "the TOML reader reads every kind of key and value, and refuses a line with no key"
  local file="$WORK/a.toml"
  printf '%s\n' "'a' = '''x'''" '"b" = 1.5' 'c = 2026-01-01' 'd = true' >"$file"
  assert_eq "$(toml_kinds "$file")" "a=string b=float c=date d=bool" "the kinds in a TOML file"
  printf '= 1\n' >"$file"
  expect_fail toml_kinds "$file"
  grep -q "line 1: no key" "${LAST_LOG}" || die "the TOML reader did not name the line with no key"
}

test_hash_forms() {
  say "an app's hash holds what Rust macros include and scripts copy, and never repeats when it cannot tell"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  plant "$repo/words/own.txt" one
  plant "$repo/words/tag.txt" one
  plant "$repo/words/two.txt" one
  plant "$repo/rs/Cargo.toml" '[package]' 'name = "rs"'
  mkdir -p "$repo/rs/src"
  cat >"$repo/rs/src/lib.rs" <<'EOF'
/* a "block */
pub const RAW: &str = r#"a "raw" one"#;
pub const MARK: char = '"';
pub const OWN: &str = include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/../words/own.txt"));
pub const TAG: &str = include_str!(concat!("../../words/", stringify!(tag), ".txt"));
macro_rules! word { ($name:literal) => { include_str!(concat!("../../words/", $name)) }; }
macro_rules! both { ($dir:literal, $name:literal) => { include_str!(concat!($dir, "/", $name)) }; }
pub const TWO: &str = word!("two.txt");
pub const TOO: &str = both!("../../words", "two.txt");
EOF
  reruns "$repo/rs" rust "$repo"/words/{own,tag,two}.txt
  printf 'pub const ANY: &str = include_str!(NAME);\n' >>"$repo/rs/src/lib.rs"
  never_repeats "$repo/rs" rust "an include no reader can follow"
  plant "$repo/bad/Cargo.toml" '[package' 'version = { workspace = true }'
  plant "$repo/bad/README.md" '# Bad'
  never_repeats "$repo/bad" rust "a Cargo.toml cargo cannot read"
  plant "$repo/js/package.json" '{ "name": "js" }'
  plant "$repo/js/package-lock.json" '{}'
  never_repeats "$repo/js" javascript "a package-lock.json that lists no packages"
  plant "$repo/data/a.txt" one
  plant "$repo/sh/test/run" '#!/usr/bin/env bash' "\$HOME/bin/tool ../../data" 'cp -r ../../data /tmp/x'
  reruns "$repo/sh" shell "$repo/data/a.txt"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m apps
  git clone -q --bare "$repo" "$repo.git"
  git -C "$repo.git" worktree add -q "$repo.git/wt"
  reruns "$repo.git/wt/sh" shell "$repo.git/wt/data/a.txt"
  plant "$repo/sh/test/run" '#!/usr/bin/env bash' 'if . ../../data/a.sh'
  never_repeats "$repo/sh" shell "a script bash cannot read"
}

test_rails_config_hash() {
  say "a Rails app's hash covers the RuboCop config its own config inherits from outside its folder"
  local lang=rails repo app
  committed_app
  hash_probes "$repo"
  plant "$repo/shared/rubocop.yml" 'AllCops:' '  NewCops: enable'
  printf 'inherit_from: ../shared/rubocop.yml\n' >"$app/.rubocop.yml"
  plant "$app/config/queue.yml" 'plugins: ../shared'
  reruns "$app" "$lang" "$repo/shared/rubocop.yml"
}

test_hook_forms() {
  say "require-bin reads the quoting, options and builtins a normal command uses"
  hook_blocks "npm, pnpm, yarn, uv and bundle run" "pnpm audit --fix"
  hook_blocks "call the bin/ script that wraps cargo" $'bash <<EOF\ncar\\\ngo test\nEOF' $'"car\\\ngo" test' "ls | xargs -i cargo test {}" "bash --norc -c 'cargo test'"
  hook_blocks "call the bin/ script that wraps pytest" "python -W error -m pytest"
  hook_blocks "commit with bin/commit" "git for-each-repo --config=x.r commit -m x"
  hook_blocks "CI and FLOW_CHECKED_APP" "command export CI=1"
  hook_blocks "the hook could not read" $'cat <<$E\nhi\n$E'
  hook_blocks "an array subscript holding" $'f() { echo $(($1)); }\nf \'a[$(ls)]\''
  hook_allows $'echo $\'\\ca\\tb\\n\'' "ls ~/bin" "unset \"\$x\"" "bash -n \"\$f\"" $'cat <<"EOF"\nhi\nEOF' \
    "git -c alias.l='log --format=\"%h \\\"x\"' l" "git config --end-of-options user.name" "read -a parts <<<x" \
    "read -aparts <<<x" "read -p name? name" "printf -vout x" "getopts ab opt" "mapfile -Cls -c 1 lines" \
    "mapfile -t -n 5 lines" "sed -n \"\$range\" f" "sed \$x -n f" "python3 --version" "python3 -X dev x.py" "npm audit --json" "pnpm audit --prod" \
    "git -- status"
}
