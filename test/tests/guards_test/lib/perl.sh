#!/usr/bin/env bash

test_time_limit_flags() {
  say "the guards find a time limit a test command sets, wherever a repo writes it, and no other command's"
  local dir="$WORK/limits"
  plant "$dir/package.json" '{ "scripts": {' '"unit": "vitest run",' '"test": "npm -w web run unit -- --timeout=5000",' \
    '"slow": "mocha -t 5000",' '"get": "curl --timeout 5 x"' '} }'
  finds timeout-flags "$dir/package.json" "3 4 "
  cat >"$dir/run.sh" <<'EOF'
#!/usr/bin/env bash
args=(--timeout 60)
pytest "${args[@]}"
bash -c "vitest --timeout=5"
curl --timeout 5 x
EOF
  finds timeout-flags "$dir/run.sh" "2 4 "
  plant "$dir/broken.sh" 'if pytest --timeout=5'
  finds timeout-flags "$dir/broken.sh" "1 "
  plant "$dir/pyproject.toml" '[tool.pytest.ini_options]' 'addopts = ["-q", "--timeout=60"]' '[tool.poe.tasks]' \
    'slow = "pytest --timeout=60"' 'get = "curl --timeout 5 x"'
  finds timeout-flags "$dir/pyproject.toml" "2 4 "
  cat >"$dir/tox.ini" <<'EOF'
[testenv]
commands = pytest --timeout=60
[pytest]
addopts = --timeout=60
EOF
  finds timeout-flags "$dir/tox.ini" "2 4 "
  plant "$dir/ci.yml" 'steps:' '  - run: pytest --timeout=60' '  - run: curl --timeout 5 x'
  finds timeout-flags "$dir/ci.yml" "2 "
}

test_comment_forms() {
  say "the guards tell a comment from a mark inside a string, a pattern, a tag or a sum"
  local dir="$WORK/comments"
  plant "$dir/a.js" "const a = \`x\\\`//y\`;" 'const c = /[/]\/\/x/.test(a);' 'const b = 1; // real'
  finds comment-lines "$dir/a.js" "3 "
  plant "$dir/a.tsx" 'const a = <List url="//x" />;' 'const b = 1; // real'
  finds comment-lines "$dir/a.tsx" "2 "
  plant "$dir/a.swift" 'let a = "x\n//y"' 'let b = 1 // real'
  finds comment-lines "$dir/a.swift" "2 "
  plant "$dir/a.py" 'width = 4' "a = f\"{width:.2f} # x\"" 'b = 1  # real'
  finds comment-lines "$dir/a.py" "3 "
  plant "$dir/a.ipynb" '{ "cells": [' '{ "cell_type": "code", "source": "a = 1\n# real" },' \
    '{ "cell_type": "code", "source": [' '"b = 2\n",' '"# real"' '] } ] }'
  finds comment-lines "$dir/a.ipynb" "2 5 "
}

test_sourced_names() {
  say "the guards follow a sourced file by name and say when one is not there"
  local dir="$WORK/sourced"
  plant "$dir/one.sh" 'ONE=1'
  plant "$dir/a.sh" '#!/usr/bin/env bash' '. ./one.sh'
  plant "$dir/b.sh" '#!/usr/bin/env bash' ". \"\$(dirname \"\$0\")/gone.sh\""
  assert_eq "$(cd "$dir" && perl "$BIN_STUBS/tests/lib/sourced-files.pl" 0 a.sh)" "one.sh" "the file a.sh sources"
  assert_eq "$(cd "$dir" && perl "$BIN_STUBS/tests/lib/sourced-files.pl" 0 b.sh)" "//unknown" "the file b.sh sources"
}

test_silencer_forms() {
  say "the guards read past a quoted bracket to a hidden Rust attribute"
  local dir="$WORK/silencers" level=allow
  plant "$dir/a.rs" '#[doc = "a ]"]' "#[$level(dead_code)]" 'fn a() {}'
  assert_eq "$(ATTRS="\\b$level\\b" perl "$BIN_STUBS/tests/lib/rust-quiet-attrs.pl" "$dir/a.rs")" "$dir/a.rs:2" \
    "what rust-quiet-attrs.pl finds past a quoted bracket"
}

test_js_call_forms() {
  say "the guards follow a test's own object into a callback whose one parameter has no parentheses"
  local dir="$WORK/calls"
  plant "$dir/a.test.ts" 'test.beforeEach(ctx => { ctx.skip(); });' 'test("c", () => {});'
  assert_eq "$(perl "$BIN_STUBS/tests/lib/js-test-calls.pl" "$dir/a.test.ts")" "skip $dir/a.test.ts:1" "what js-test-calls.pl finds"
}
