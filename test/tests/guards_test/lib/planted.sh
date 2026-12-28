#!/usr/bin/env bash

test_planted_repo() {
  say "the guards name each violation planted in a fresh repo"
  local repo lang probe token form line msg
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo"
  local cfg="$repo/cfg" cov="$repo/coverage-config"
  printf '# Probe\n\nA probe rule.\n' >"$repo/.claude/rules/probe.md"
  expect_ok "$repo/bin/stamp-rules" "$repo/.claude/rules/probe.md"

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
    printf '%s\n' 'from warnings import simplefilter as quiet' "quiet(\"$form\")" 'warnings.resetwarnings()' \
      "@pytest.mark.filterwarnings(\"error::UserWarning\", \"$form::DeprecationWarning\")" 'def test_a():' '    pass' \
      "warnings.simplefilter(\"error\" if STRICT else \"$form\")" \
      'DOC = """Call warnings.simplefilter to quiet a run."""' 'warnings.warn("plain")'
  } >"$repo/quiet/test_quiet.py"
  local q='\"' nl='\n'
  printf '%s\n' '{' ' "cells": [' "  {\"cell_type\": \"markdown\", \"source\": [\"warnings.simplefilter(${q}$form${q})$nl\"]}," \
    '  {"cell_type": "code", "source": [' "   \"import warnings$nl\"," "   \"warnings.simplefilter(${q}$form${q})$nl\"," \
    "   \"warnings.simplefilter($nl\"," "   \"    ${q}$form${q},$nl\"," "   \")$nl\"," \
    "   \"!echo it's$nl\"," "   \"warnings.simplefilter(${q}error${q})$nl\"" '  ]}' ' ]' '}' >"$repo/quiet/quiet.ipynb"
  printf '%s\n' '[tool.pytest.ini_options]' "filterwarnings = [\"$form::DeprecationWarning\"]" >"$repo/quiet/pyproject.toml"

  plant_bad_configs "$cfg/bad" "$repo"
  plant_guard_branches "$repo"

  local skips="$repo/skips"
  plant_skips "$skips"

  plant_timeouts "$repo/timeouts"
  mkdir -p "$repo/vt" "$repo/vt2"
  printf '{ "scripts": { "test": "node --test --test-skip-pattern=hidden", "lint": "biome lint" } }\n' >"$repo/vt/package.json"
  printf '{ "scripts": { "t": "node --test --test-rerun-failures", "c": "node --config-file=n.json --test" } }\n' \
    >"$repo/vt2/package.json"

  mkdir -p "$cov/bad/test" "$cov/bad/App.xcodeproj/xcshareddata/xcschemes"
  printf "require 'simplecov'\nSimpleCov.start do\n  minimum_coverage line: 90, branch: 100\n  add_filter 'app/payments'\nend\n" >"$cov/bad/test/test_helper.rb"
  printf '{ "defaultOptions": { "codeCoverage": false } }\n' >"$cov/bad/App.xctestplan"
  printf '<TestAction onlyGenerateCoverageForSpecifiedTargets = "YES">\n' >"$cov/bad/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme"

  mkdir -p "$repo/web/dist" "$repo/web/bin" "$repo/rails/vendor/bundle/ruby"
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
  chmod +x "$repo/web/bin/ci"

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
  printf 'npm ci\n' >>"$repo/bin/_typescript/dependencies"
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
let 'mask <<= 1'
# flagged after let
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
tags = "##{ITEMS.join(" #")}" + %w[
  a #b
].first
# flagged after a string in an interpolation and a word list over lines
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
    'let doc = """' '  see http://example.com' '  """' '// flagged' |
    tee "$notes/Package@swift-5.9.swift" >"$notes/Package.swift"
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
    '    """' '// flagged' 'let k = try /\d+/.wholeMatch(in: s) // flagged after a bare try regex' \
    'let u = #/https?://.+/#' >"$notes/Body.swift"
  printf '%s\n' 'a { background: url(http://x); }' '/* flagged */' >"$notes/s.css"
  svelte_notes "$notes"
  printf '%s\n' '# flagged' 'dist/' >"$notes/.gitignore"
  printf '%s\n' '#!/usr/bin/env python3' 'value = "#"  # flagged' >"$notes/pytool"
  printf '%s\n' '#!/usr/bin/env ruby' '# flagged' "puts '#'" >"$notes/rbtool"
  printf '%s\n' '#!/bin/sh' 'echo "#" # flagged' >"$notes/shtool"
  printf '%s\n' 'no shebang' '# not a comment here' >"$notes/plain"
  printf '%s\n' 'if then' '# hidden behind a parse error' >"$notes/broken.sh"
  printf '%s\n' 'if then' >"$notes/hashless.sh"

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
  for line in quiet.svelte:2 quiet.svelte:5 svelte.config.js:2; do
    grep -q "comment-plants/$line: suppression comment" "${LAST_LOG}" || die "a silenced Svelte warning passed: $line"
  done
  for line in 7 8 9 10 11 12 13 14 15 16 17; do
    grep -q "analysis.ipynb:$line: suppression comment" "${LAST_LOG}" || die "a notebook suppression on line $line passed"
  done
  for line in 7 8 9 10 11 12 13 14 15 16 17 18; do
    grep -q "analysis.ipynb:$line: a comment" "${LAST_LOG}" || die "a comment in a notebook's code cell on line $line passed"
  done
  grep -q "analysis.ipynb:3:" "${LAST_LOG}" && die "a notebook's markdown cell was flagged"
  grep -q "analysis.ipynb:19:" "${LAST_LOG}" && die "a notebook's plain code line was flagged"
  for line in 4 6 7 11 19 21 22 23 26; do
    grep -q "quiet/test_quiet.py:$line: suppression comment" "${LAST_LOG}" || die "a Python warnings filter on line $line passed"
  done
  for line in 14 15 16 20 24 27 28; do
    grep -q "quiet/test_quiet.py:$line:" "${LAST_LOG}" && die "a warnings filter that raises was flagged on line $line"
  done
  for line in 6 7; do
    grep -q "quiet/quiet.ipynb:$line: suppression comment" "${LAST_LOG}" || die "a notebook warnings filter on line $line passed"
  done
  for line in 3 10 11; do
    grep -q "quiet/quiet.ipynb:$line:" "${LAST_LOG}" && die "a notebook line that keeps warnings raising was flagged: $line"
  done
  grep -q "quiet/pyproject.toml:2: sets which warnings pytest raises" "${LAST_LOG}" ||
    die "pytest's filterwarnings setting passed"
  check_bad_configs
  check_guard_branches "$repo"
  check_skips
  check_timeouts
  for msg in "vt/package.json: the test script narrows which tests node --test runs" \
    "vt2/package.json: the t script" "vt2/package.json: the c script"; do
    grep -qF "guards: $msg" "${LAST_LOG}" || die "a runner setting that leaves tests out was not caught: $msg"
  done
  grep -qF "guards: vt/package.json: the lint" "${LAST_LOG}" && die "a script that runs no test was flagged"
  for msg in "test/test_helper.rb: starts SimpleCov without minimum_coverage line: 100, branch: 100" \
    "test/test_helper.rb:4: leaves files out of coverage" \
    "App.xctestplan:1: turns code coverage off" \
    "App.xcodeproj/xcshareddata/xcschemes/App.xcscheme:1: turns code coverage off"; do
    grep -qF "coverage-config/bad/$msg" "${LAST_LOG}" || die "narrowed coverage was not caught: $msg"
  done
  grep -qF "web/dist/app.js: build or coverage output" "${LAST_LOG}" || die "tracked build output was not caught"
  grep -qF "web/lcov.info: build or coverage output" "${LAST_LOG}" || die "a coverage report was not caught"
  grep -qF "web/app.tsbuildinfo: build or coverage output" "${LAST_LOG}" || die "a TypeScript build info file was not caught"
  grep -qF "rails/vendor/bundle/ruby/gem.rb: build or coverage output" "${LAST_LOG}" || die "an installed gem was not caught"
  grep -qF ".gitignore does not ignore coverage/" "${LAST_LOG}" || die "a missing ignore line was not caught"
  grep -qF "web/bin/ci: a gate script inside an app" "${LAST_LOG}" || die "a gate script inside an app was not caught"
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
  for plant in a.ts c.tsx b.ts s.sh r.rb p.py t.toml y.yml Package.swift Package@swift-5.9.swift Body.swift lib.rs s.css C.svelte .gitignore pytool rbtool shtool; do
    expected="$(grep -n flagged "$notes/$plant" | cut -d: -f1 | tr '\n' ' ')"
    actual="$(sed -nE "s|^guards: comment-plants/$plant:([0-9]+): a comment.*|\1|p" "${LAST_LOG}" | tr '\n' ' ')"
    assert_eq "$actual" "$expected" "comments found in $plant"
  done
  grep -qF "comment-plants/plain:" "${LAST_LOG}" && die "a file with no shebang was scanned for comments"
  grep -qF "comment-plants/broken.sh: could not be read as bash, so its comments cannot be checked" "${LAST_LOG}" ||
    die "a script the parser cannot read passed the comment scan"
  grep -qF "comment-plants/hashless.sh: could not be read as bash" "${LAST_LOG}" && die "a script with no # was parsed for comments"
  grep -q "long.md: 47 lines (cap 20)" "${LAST_LOG}" || die "rule cap not enforced"
  grep -q "unstamped.md: no audit stamp; bin/commit reviews and stamps a rule once its text changes" "${LAST_LOG}" ||
    die "missing stamp not caught"
  grep -q "probe.md: audit stamp does not match its body; bin/commit reviews and stamps a rule once its text changes" "${LAST_LOG}" ||
    die "stale stamp not caught"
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

  perl -pi -e 's/^MAX_AUTHORED_BYTES=65536$/MAX_AUTHORED_BYTES=99999/' "$repo/tests/guards"
  expect_fail "$repo/tests/run"
  grep -q "does not fail big.txt: 65537 bytes, over the 65536-byte cap" "${LAST_LOG}" || die "raised cap not caught"
}

svelte_notes() {
  cat >"$1/C.svelte" <<'EOF'
<script module>
  // flagged
  const url = "http://x";
</script>

<script
  lang="ts"
  generics="T extends Map<string, number>"
>
  let { a, items } = $props(); /* flagged */
  const near = `${a} // not`;
</script>

<!-- flagged -->
<!-- flagged where it starts
  and nowhere else
-->
<a href="http://x" title="it's // fine">don't // stop, a < b /* nor this */</a>
<a href=//x.example>plain</a>
{#if a / 2 > 1}
  <button type="button" onclick={() => pick(a) /* flagged */}>{a.replace("/", "//")}</button>
{:else if a}
  <p class="big {a ? '//' : `${a}//`}">{@html a}</p>
{/if}
{#each items as item (item)}
  <input value={item} />
  <!-- flagged after an unclosed tag -->
{/each}
<div class="x">
  {a // flagged inside an expression
  }
</div>

<style>
  a {
    background: url(http://x);
    /* flagged */
  }
</style>
EOF
  printf '%s\n' '<p>a</p>' "<!-- svelte-""ignore a11y_missing_attribute -->" '<img src="a.png" />' '<script>' \
    "  // svelte-""ignore state_referenced_locally" '</script>' >"$1/quiet.svelte"
  printf '%s\n' 'export default {' "  compilerOptions: { warning""Filter: () => false }," '};' >"$1/svelte.config.js"
}
