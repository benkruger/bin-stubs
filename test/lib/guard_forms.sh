#!/usr/bin/env bash

found_lines() {
  sed -nE "s#^guards: ($1:[0-9]+): $2.*#\1#p" "${LAST_LOG}" | sort -u -t: -k1,1 -k2,2n | sed "s#^$1:##" | tr '\n' ' ' |
    sed 's/ $//'
}

assert_found() {
  assert_eq "$(found_lines "$1" "$2")" "$3" "the lines of $1 reported as: $2"
}

forms_repo() {
  repo="$(bare_guards)"
  keep "$repo"
}

COMMENT_FOUND="a comment"
SKIP_FOUND="a test that does not run"

test_ruby_comments() {
  say "guards read Ruby comments with Ruby's own parser"
  local repo
  forms_repo
  cat >"$repo/label.rb" <<'EOF'
# -*- mode: ruby; frozen-string-literal: true -*-
# encoding: utf-8
validates :color, format: { with: /\A#[0-9a-f]+\z/ }
x = { a => /#/, hash: /"#/ }
y = ok ? /#/ : /b#/
z = "##{x}" + ?#
w = %w[# x] + [%q(#), %r{\A#!/}]
t = <<~TXT
  # not one
TXT
name.match?(/#/)
# a real comment
v = { with: /\A[^"]+\z/ }
u = 1 # another
=begin
a block
=end
# frozen_string_literal: true
__END__
# Heading
EOF
  printf '%s\n' '# frozen_string_literal: maybe' '# note: keep this' '# -*- a real comment -*-' '# -*- encoding: utf-8 -*-' \
    'X = 1' >"$repo/magic.rb"
  printf '%s\n' '#!/usr/bin/env ruby' '# -*- encoding: utf-8 -*-' 'puts 1' >"$repo/tool"
  printf '# a comment\n' >"$repo/only.rb"
  printf '%s\n' '# a comment' 'type Query {' '  users(first: Int!): [User!]! # not at the start' '}' >"$repo/api.schema"
  run_log "$repo/tests/guards"
  assert_found label.rb "$COMMENT_FOUND" "12 14 15 16 17 18"
  assert_found magic.rb "$COMMENT_FOUND" "1 2 3"
  assert_found only.rb "$COMMENT_FOUND" "1"
  assert_found tool "$COMMENT_FOUND" ""
  assert_found api.schema "$COMMENT_FOUND" "1"
}

test_rule_citations() {
  say "guards pass a rule citing a Markdown file at the root or in its own app, and fail one that is missing"
  local repo
  forms_repo
  mkdir -p "$repo/.claude/rules" "$repo/docs" "$repo/web/.claude/rules" "$repo/web/docs"
  printf '# Notes\n' | tee "$repo/CONTRIBUTING.md" "$repo/docs/setup.md" "$repo/web/STYLE.md" >"$repo/web/docs/api.md"
  printf '# Root\n\nSee \x60CONTRIBUTING.md\x60, \x60docs/setup.md\x60, \x60absent.md\x60 and \x60docs/gone.md\x60.\n' \
    >"$repo/.claude/rules/root.md"
  printf '# App\n\nSee \x60STYLE.md\x60, \x60docs/api.md\x60, \x60root.md\x60, \x60docs/setup.md\x60 and \x60gone.md\x60.\n' \
    >"$repo/web/.claude/rules/app.md"
  run_log "$repo/tests/guards"
  assert_eq "$(sed -n 's/^guards: \(.*\): cites missing /\1 /p' "${LAST_LOG}" | sort | tr '\n' ',')" \
    ".claude/rules/root.md absent.md,.claude/rules/root.md docs/gone.md,web/.claude/rules/app.md gone.md," \
    "the missing files reported"
}

test_claude_rule_names() {
  say "guards fail CLAUDE.md naming a rule, not a page whose name ends the same way"
  local repo
  forms_repo
  mkdir -p "$repo/.claude/rules"
  printf '# Rule\n' | tee "$repo/.claude/rules/e2e.md" "$repo/.claude/rules/packages.md" "$repo/.claude/rules/probe.md" \
    >"$repo/.claude/rules/no-warnings.md"
  printf '# Project\n\nRead docs/e2e.md, docs/our-e2e.md, npm-packages.md and \x60no-warnings.md\x60; then .claude/rules/probe.md.\n' \
    >"$repo/CLAUDE.md"
  run_log "$repo/tests/guards"
  assert_eq "$(sed -n 's/^guards: CLAUDE.md: names the rule //p' "${LAST_LOG}" | sort | tr '\n' ' ')" "no-warnings.md probe.md " \
    "the rules CLAUDE.md names"
}

test_generated_suppressions() {
  say "guards leave a generated file its generator's header and still fail its skipped tests"
  local repo name
  forms_repo
  mkdir -p "$repo/gen" "$repo/src"
  printf '/* eslint%s */\nexport const a = 1;\n' "-disable" | tee "$repo/gen/gql.ts" >"$repo/src/gql.ts"
  printf 'import warnings\n\nwarnings.filterwarnings%s)\n' '("ignore"' | tee "$repo/gen/gql_pb2.py" >"$repo/src/gql_pb2.py"
  printf '%s\n' "#![al""low(dead_code)]" "#[test]" "#[ig""nore]" "fn a() {}" | tee "$repo/gen/bind.rs" >"$repo/src/bind.rs"
  printf 'import pytest\n\n\n@pytest.mark.sk%s\ndef test_a():\n    pass\n' ip >"$repo/gen/test_a.py"
  printf 'gen/** linguist-generated\n' >"$repo/.gitattributes"
  run_log "$repo/tests/guards"
  for name in src/gql.ts src/gql_pb2.py src/bind.rs; do
    [ -n "$(found_lines "$name" "suppression comment")" ] || die "an authored suppression passed in $name"
  done
  assert_found "gen/[a-z0-9_.]+" "suppression comment" ""
  assert_found gen/bind.rs "a Rust attribute" "3"
  assert_found src/bind.rs "a Rust attribute" "1 3"
  assert_found gen/test_a.py "$SKIP_FOUND" "4"
}

test_vendored_files() {
  say "guards leave alone a vendored file an app serves or gives its tests, and no other"
  local repo name served=("web/public/my lib/chart.js" web/e2e/fixtures/chart.js public/chart.js)
  forms_repo
  for name in "${served[@]}" web/src/chart.js web/public/own.js web/src/public/chart.js; do
    mkdir -p "$repo/${name%/*}"
    {
      printf '/* chart */\n/* eslint%s */\nvar chart = "' "-disable"
      printf '%070000d";\n' 0
    } >"$repo/$name"
  done
  printf 'chart.js linguist-vendored\n' >"$repo/.gitattributes"
  run_log "$repo/tests/guards"
  for name in "${served[@]}"; do
    grep -qF "guards: $name:" "${LAST_LOG}" && die "the guards failed $name, which is vendored"
  done
  for name in web/src/chart.js web/public/own.js web/src/public/chart.js; do
    grep -qE "^guards: $name: [0-9]+ bytes" "${LAST_LOG}" || die "the guards passed the size of $name"
    [ -n "$(found_lines "$name" "suppression comment")" ] || die "the guards passed the suppression in $name"
    [ -n "$(found_lines "$name" "a comment")" ] || die "the guards passed the comment in $name"
  done
}

unignored() {
  run_log "$1/tests/guards"
  sed -n 's/^guards: \.gitignore does not ignore \([^ ]*\).*/\1/p' "${LAST_LOG}" | tr '\n' ' '
}

test_ignored_output() {
  say "guards ask git which output folders the repo's own .gitignore leaves out"
  local repo shipped
  forms_repo
  shipped="$(cat "$repo/.gitignore")"
  assert_eq "$(unignored "$repo")" "" "with the lines bin/copy-list gives"
  printf '%s\n' "$shipped" | sed 's,/$,,' >"$repo/.gitignore"
  ln -s /tmp "$repo/node_modules"
  assert_eq "$(unignored "$repo")" "" "with no slash after a folder"
  rm "$repo/node_modules"
  printf '%s\n' "$shipped" '!build/' >"$repo/.gitignore"
  assert_eq "$(unignored "$repo")" "build/ " "after a line that takes one back"
  printf '%s\n' "$shipped" | sed 's,^dist/$,/dist/,;s,^coverage/$,app/coverage/,' >"$repo/.gitignore"
  assert_eq "$(unignored "$repo")" "dist/ coverage/ " "with one folder matched in one place"
  printf '%s\n' "$shipped" | sed '/^target/d' >"$repo/.gitignore"
  printf 'target/\n' >>"$repo/.git/info/exclude"
  assert_eq "$(unignored "$repo")" "target/ " "with one only this clone ignores"
}

replayed() {
  local repo="$1" file="$2" was
  was="$(cat "$repo/$file")"
  run_log env XDG_CACHE_HOME="$WORK/passes" "$repo/tests/guards"
  ! grep -q "shellcheck reported findings" "${LAST_LOG}" || die "a script whose names are all set was failed: $file"
  printf 'other=app\n' >"$repo/$file"
  run_log env XDG_CACHE_HOME="$WORK/passes" "$repo/tests/guards"
  grep -q "SC2154" "${LAST_LOG}" || die "the guards replayed a pass after $file changed"
  printf '%s\n' "$was" >"$repo/$file"
}

test_swift_limits() {
  say "guards fail a Swift time limit on a suite and pass a fixed one on a single test"
  local repo
  forms_repo
  mkdir -p "$repo/ios/Tests"
  cat >"$repo/ios/Tests/QuizTests.swift" <<'EOF'
import Testing

@Suite("quiz", .serialized, .timeLimit(.minutes(5)))
struct QuizTests {
  @Test(.timeLimit(.minutes(1))) func one() {}
  @Test("long", .tags(.slow), .timeLimit(.minutes(limit))) func two() {}
  @Test(
    "wrapped",
    .timeLimit(
      .minutes(0)
    )
  )
  func three() {}
  @Test(arguments: [Mode.timeLimit(30), .timeLimit(60)]) func four(mode: Mode) {}
  @Test func five() { #expect(Quiz(mode: .timeLimit(30)).timeLimit(2) == ".timeLimit(.minutes(9))") }
  @Test(TimeLimitTrait.timeLimit(.minutes(1))) func six() {}
}
let slow: TimeLimitTrait = .timeLimit(.minutes(9))
EOF
  run_log "$repo/tests/guards"
  assert_found ios/Tests/QuizTests.swift "raises the test time limit" "3 6 9 16 18"
  assert_found ios/Tests/QuizTests.swift "$SKIP_FOUND" ""
}

test_clean_names() {
  say "guards pass a clean name that only looks like a focused test or a silenced lint"
  local repo
  forms_repo
  mkdir -p "$repo/web/tests" "$repo/core/src" "$repo/deep" "$repo/plain" "$repo/broken" "$repo/ios/Tests" "$repo/app/alerts"
  cat >"$repo/web/tests/model.test.ts" <<'EOF'
import { xit as later } from "vitest";
await model.fit([1], () => 2);
model?.fit("a", done);
const note = "a good fit (really)";
fit(box, page);
expect(fit(box)).toBe(1);
EOF
  cat >"$repo/web/tests/resize.test.ts" <<'EOF'
import { fit } from "../src/resize";
fit("contain", (size) => size);
EOF
  sed -e 's/@/x/;s/%/f/' >"$repo/web/tests/focus.test.js" <<'EOF'
@it("a", () => {});
%it("b", async function () {});
%it("c", handler);
@describe("d", () => {});
%describe("e", () => {});
  @test ("f", () => {});
EOF
  cp "$repo/web/tests/focus.test.js" "$repo/web/fit.js"
  printf '%s\n' '[package]' 'name = "core"' '' '[lints]' 'workspace = true' >"$repo/plain/Cargo.toml"
  printf '%s\n' '[workspace.lints.rust]' 'unsafe_code = "forbid"' \
    'unexpected_cfgs = { level = "warn", check-cfg = ["cfg(target_os, values(\"cygwin\"))"] }' '' '[workspace.lints.clippy]' \
    'pedantic = { level = "deny", priority = -1 }' 'all = "warn"' >"$repo/core/Cargo.toml"
  printf '%s\n' '[lints]' 'rust = { dead_code = "al''low" }' '[lints.clippy]' 'pedantic = {' '  level = "al''low" }' \
    "\"all\" = 'al""low'" 'style = 1' >"$repo/deep/Cargo.toml"
  printf '[lints\n' >"$repo/broken/Cargo.toml"
  printf '%s\n' "#[case(read().ex""pect(1))]" "#[case(set.al""low(1))]" "fn a() {}" \
    "#[strum_discriminants(name(bad), al""low(dead_code))]" "#[cfg_attr(unix, cfg_attr(test, ex""pect(dead_code)))]" "struct B;" \
    >"$repo/core/src/lib.rs"
  cat >"$repo/ios/Tests/SpyTests.swift" <<'EOF'
final class Spy: Recorder {
  override func record(_ event: String) {}
  override func perform(_ request: Request) {}
}
final class ChildTests: AppTestCase {
  override func record(_ issue: XCTIssue) {}
  open override func perform(
    _ run: XCTestRun
  ) {}
  override func invokeTest() {}
  override class var defaultTestSuite: XCTestSuite { XCTestSuite() }
}
EOF
  printf '%s\n' 'Alerts::Warning.new' 'module Alerts' '  module Warning' '  end' '  Warning.new' 'end' 'scope :with_warnings' \
    'user.silence_warnings' 'record.with_warnings { 1 }' >"$repo/app/alerts/warning.rb"
  printf '%s\n' 'Kernel.silence_warnings { 1 }' 'with_warnings(nil, &work)' 'Kernel::Warning[:deprecated] = !true' \
    'Object::Warning.ignore(:x)' >"$repo/app/hush.rb"
  run_log "$repo/tests/guards"
  assert_found web/tests/model.test.ts "$SKIP_FOUND" ""
  assert_found web/tests/resize.test.ts "$SKIP_FOUND" ""
  assert_found web/fit.js "$SKIP_FOUND" ""
  assert_found web/tests/focus.test.js "$SKIP_FOUND" "1 2 3 4 5 6"
  assert_found "(core|plain)/Cargo.toml" "a lint level" ""
  assert_found deep/Cargo.toml "a lint level" "2 5 6 7"
  grep -q "^guards: broken/Cargo.toml: could not be read as TOML" "${LAST_LOG}" || die "a Cargo.toml nothing can read passed"
  assert_found core/src/lib.rs "a Rust attribute" "4 5"
  assert_found ios/Tests/SpyTests.swift "$SKIP_FOUND" "6 7 10 11"
  assert_found app/alerts/warning.rb "suppression comment" ""
  assert_found app/hush.rb "suppression comment" "1 2 3 4"
}

jsx_forms() {
  sed -e "s,@,/,g" >"$1/Page.js" <<'EOF'
export const Page = () => <p>See https://example.com and it's fine</p>;
export const less = (a, b) => a < b && b / 2 > 1;
export const Link = () => <a href="https://example.com">home</a>;
export const slash = (ok, x) => {
  if (ok) /\/\/ it's/.test(x);
  while (next(ok)) /\/\//.test(x);
  return half(ok) / 2 / 1;
};
@@ flagged
EOF
  cp "$1/Page.js" "$1/Page.jsx"
  cp "$1/Page.js" "$1/Page.mjs"
  cp "$1/Page.js" "$1/Page.tsx"
  sed -e "s,@,/,g" >"$1/Pick.tsx" <<'EOF'
const same = <T,>(v: T) => v;
export const Pick = () => (
  <Select<Option, () => void> options={o}>See https://example.com</Select>
);
export const Pair = () => (
  <Select<Map<string, Option>>
    @@ flagged
    options={o}
    link="https://example.com"
    @* flagged *@
  >
    It's https://example.com
  </Select>
);
export const Icon = () => (
  <path
    d="M0 0
      L1 1"
    fill="none"
    @@ flagged
    stroke={same(1)}
  />
);
EOF
}

test_own_hooks() {
  say "guards pass an app's own function that shares a test hook's name"
  local repo
  forms_repo
  mkdir "$repo/web"
  printf '%s\n' 'import { after } from "./timing";' 'after(() => {}, Number("500"));' >"$repo/web/app.ts"
  printf '%s\n' 'function before(work, wait) {' '  setTimeout(work, wait);' '}' 'before(() => {}, delay);' >"$repo/web/own.js"
  printf '%s\n' 'beforeEach(() => {}, LONG);' >"$repo/web/vitest.setup.ts"
  printf '%s\n' 'import { after } from "node:test";' 'after(() => {}, LONG);' >"$repo/web/a.test.ts"
  printf '%s\n' 'import { afterEach, test } from "./fixtures";' 'afterEach(() => {}, LONG);' >"$repo/web/b.test.ts"
  run_log "$repo/tests/guards"
  assert_found web/app.ts "raises the test time limit" ""
  assert_found web/own.js "raises the test time limit" ""
  assert_found web/vitest.setup.ts "raises the test time limit" "1"
  assert_found web/a.test.ts "raises the test time limit" "2"
  assert_found web/b.test.ts "raises the test time limit" "2"
}

test_comment_kinds() {
  say "guards find a comment in every file kind the rule names and pass a line a tool reads"
  local repo plant expected
  forms_repo
  mkdir "$repo/kinds"
  cat >"$repo/kinds/index.html" <<'EOF'
<!doctype html>
<!--[if IE]><p>old</p><![endif]-->
<div id="app" title="<!-- no -->"><!--app-html--></div>
<!--#include virtual="/top.html" -->
<!--# include virtual="/header" wait="yes" -->
<!--# if expr="$x = /a/" --><!--# elif expr="$y" --><!--# else --><!--# endif -->
<!--#echo var="name" default="no" --><!--# block name="one" --><!--# endblock -->
<!--# flagged if the page is old -->
<!--#flagged -->
<!--#else flagged -->
<!-- inject:js --><!-- endinject --><!-- head:inject:css --><!-- bower:js --><!-- endbower -->
<!-- build:js scripts/main.js --><!-- endbuild --><!-- INLINE_JS --><!-- ssr-outlet -->
<!-- jhipster-needle-add-entity-to-menu - JHipster will add entities to the menu here -->
<!-- top --><p>flagged</p>
<!-- Sidebar --><p>flagged</p>
<!-- HEADER --><p>flagged</p>
<!-- inject the flagged part -->
<!--TODO--><p>flagged</p>
<!--fixme:--><p>flagged</p>
<!-- flagged -->
<p>https://example.com // text</p>
<script src="https://example.com/a.js"></script>
<script type="module">
  const url = "https://example.com";
  // flagged
</script>
<script type="application/ld+json">{ "@id": "https://example.com" }</script>
<style>
  a { background: url(https://example.com/a.png); }
  /* flagged */
</style>
<title>a <!-- b --></title>
<script-loader>https://example.com // text</script-loader>
<style-guide>/* text */</style-guide>
<title-bar>a</title-bar><!-- flagged -->
<textarea-autosize></textarea-autosize><!-- flagged -->
<p>
  <!-- flagged
  twice --></p>
EOF
  cat >"$repo/kinds/site.scss" <<'EOF'
@import url(//fonts.example.com/css);
@font-face { src: url(https://cdn.example.com/inter.woff2); }
.a { content: "// no"; background: url( https://example.com/a.png ); }
.b { width: math.div(4px, 2); } // flagged
/* flagged */
.c { background: url("https://example.com"); /* flagged */ }
EOF
  cp "$repo/kinds/site.scss" "$repo/kinds/site.less"
  { printf '<p>a</p>\n<style-guide>/* text */</style-guide>\n<style lang="scss">\n' && cat "$repo/kinds/site.scss" && printf '</style>\n'; } >"$repo/kinds/Card.svelte"
  cat >"$repo/kinds/Dockerfile" <<'EOF'
# syntax=docker/dockerfile:1
# escape=\
FROM alpine
# syntax=flagged
RUN echo "# no" \
  # flagged
  hi
COPY <<EOT /etc/app.conf
# kept in the file
EOT
RUN <<-'ONE' cat <<TWO
	# kept
	ONE
# kept
TWO
  # flagged
RUN echo $((1 <<2))
COPY <<robots.txt <<"start up.sh" /dir/
# kept
robots.txt
# kept
start up.sh
RUN 3<<-end-of-file cat <&3
# kept
	end-of-file
# flagged
EOF
  cp "$repo/kinds/Dockerfile" "$repo/kinds/web.Dockerfile"
  sed -e 's/@/\t/' >"$repo/kinds/Makefile" <<'EOF'
# flagged
all: build
@echo "#no" '\
# no'
@# flagged
define BODY
# kept
endef
HASH := \#
  # flagged
build: all ## flagged
A := 1 # flagged
B := a \
  b # flagged
@echo hi # kept
C := a;b # flagged
C := a#flagged
run: ; echo "# kept"
run: C = 1 # flagged
D := $(shell echo '#' ')') ${subst \#,x,a}
D := $(call f,(a # kept),b) # flagged
D := $(broken # kept
E := a\\# flagged
E := a\\\#b
E := a$$# flagged
define F # flagged
x # kept
define G
endef
y # kept
endef # flagged
ifdef A # flagged
else # flagged
endif # flagged
EOF
  cp "$repo/kinds/Makefile" "$repo/kinds/rules.mk"
  printf '%s\n' '.RECIPEPREFIX := >' 'all: # flagged' '> echo hi # kept' >"$repo/kinds/prefix.mk"
  cat >"$repo/kinds/.env.example" <<'EOF'
# flagged
COLOR=#fff
URL=https://example.com/#top
KEY="one
# kept
two"
  # flagged
PORT=3000 # flagged
SECRET="a#b" # flagged
NAME='it # is' # flagged
HOST=a#b
WORDS=one two	# flagged
SAID="a \" # b"
EMPTY= # read as a value by some
TEXT=say "a # b"
MORE="one
two" # flagged
EOF
  printf '%s\n' '[tool]' 'color = #fff' '# flagged' '; flagged' >"$repo/kinds/setup.cfg"
  cp "$repo/kinds/setup.cfg" "$repo/kinds/tox.ini"
  cp "$repo/kinds/setup.cfg" "$repo/kinds/.editorconfig"
  cat >"$repo/kinds/App.xcconfig" <<'EOF'
#include "../a//b.xcconfig"
SITE = https:/$()/example.com
// flagged
A = 1 // flagged
EOF
  printf '%s\n' 'dist' '# flagged' >"$repo/kinds/.dockerignore"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "$#"' '#' 'true # flagged' >"$repo/kinds/bare.sh"
  run_log "$repo/tests/guards"
  for plant in index.html site.scss site.less Card.svelte Dockerfile web.Dockerfile Makefile rules.mk prefix.mk .env.example setup.cfg tox.ini \
    .editorconfig App.xcconfig .dockerignore bare.sh; do
    expected="$(grep -nE 'flagged|^#$' "$repo/kinds/$plant" | cut -d: -f1 | tr '\n' ' ')"
    assert_found "kinds/$plant" "a comment" "${expected% }"
  done
}

test_middleware_code() {
  say "guards pass middleware and job code that shares a test's words, and find a skip in a fixture"
  local repo
  forms_repo
  mkdir "$repo/web"
  cat >"$repo/web/middleware.ts" <<'EOF'
import type { TaskContext } from "./jobs.js";
import type { TestContext } from "some-queue";
app.use(async (ctx, next) => {
  if (ctx.skip) return;
  await next();
});
app.use((error, req, res, next) => {
  res.setTimeout(5000);
});
export const run = (job: TaskContext, other: TestContext) => {
  job.fail("no data");
  other.skip();
};
EOF
  printf '%s\n' 'export interface TaskContext {' '  fail(reason: string): void;' '}' 'const stop = (c: TaskContext) => c.fail("x");' \
    >"$repo/web/jobs.ts"
  printf '%s\n' 'export type { TestContext } from "vitest";' >"$repo/web/context.ts"
  printf '%s\n' 'import type { TestContext } from "./context";' 'export const leave = (c: TestContext) => c.sk''ip();' \
    >"$repo/web/leave.ts"
  printf '%s\n' 'import type { TestInfo } from "@playwright/test";' 'export const quit = (info: TestInfo) => info.sk''ip();' \
    >"$repo/web/quit.ts"
  cat >"$repo/web/fixtures.ts" <<'EOF'
import { test as base } from "vitest";
export const test = base.extend({
  page: async ({ sk@ip }, use) => {
    await use(1);
  },
});
export const more = base.extend("row", async (ctx) => ctx.sk@ip());
more.use({ page: async (ctx, use) => ctx.sk@ip() });
EOF
  sed -e 's/@//' "$repo/web/fixtures.ts" >"$repo/web/fixtures.new"
  mv "$repo/web/fixtures.new" "$repo/web/fixtures.ts"
  run_log "$repo/tests/guards"
  assert_found web/middleware.ts "$SKIP_FOUND" ""
  assert_found web/middleware.ts "raises the test time limit" ""
  assert_found web/jobs.ts "$SKIP_FOUND" ""
  assert_found web/leave.ts "$SKIP_FOUND" "2"
  assert_found web/quit.ts "$SKIP_FOUND" "2"
  assert_found web/fixtures.ts "$SKIP_FOUND" "3 7 8"
}

test_vite_test_keys() {
  say "guards pass a web server's timeout and leave which tests Vitest runs to bin/test, which asks Vitest"
  local repo
  forms_repo
  mkdir "$repo/web" "$repo/app"
  cat >"$repo/web/vite.config.ts" <<'EOF'
export default defineConfig({
  plugins: [mdx({ test: /\.md$/ })],
  build: {
    rollupOptions: { output: { codeSplitting: { groups: [{ name: "vendor", test: /node_modules/ }] } } },
  },
  "module": { rules: [{ test: pattern, use: "raw" }] },
  test: { globals: true },
});
EOF
  printf '%s\n' 'export default {' '  webServer: { command: "serve", timeout: 120 * 1000 },' '  expect: { timeout: 10_000 },' '};' \
    >"$repo/web/playwright.config.ts"
  cat >"$repo/app/vitest.config.ts" <<'EOF'
export default mergeConfig(shared, defineConfig(() => ({
  test: {
    exclude: [...configDefaults.exclude, "e2e/**"],
    "projects": ["./vitest.unit.config.ts", { test: { name: "web", include: ["tests/web/**"] } }],
  },
})));
EOF
  run_log "$repo/tests/guards"
  assert_found "(web|app)/.*" "" ""
}

test_bodyless_tests() {
  say "guards fail a test given no body and pass one whose body has a name"
  local repo
  forms_repo
  mkdir -p "$repo/web/tests" "$repo/web/src"
  cat >"$repo/web/tests/a.test.ts" <<'EOF'
test("a", body);
test.each(rows)("b", (row) => row);
expect(pattern.test("c")).toBe(true);
describe("d", () => {});
test("e");
it(
  `f "g"`,
);
test.concurrent('h // i');
test.each(rows)("j");
test(
  "k",
  () => {},
);
EOF
  printf '%s\n' 'const test = (value) => /a/.test(value);' 'test("b");' >"$repo/web/tests/own.test.ts"
  printf '%s\n' 'function setup() {' '  return { test: (name) => name };' '}' 'const { test } = setup();' 'test("b");' \
    >"$repo/web/tests/made.test.ts"
  printf '%s\n' 'test("b");' >"$repo/web/src/check.ts"
  printf '%s\n' 'import { it } from "node:test";' 'import { test } from "../src/glob.js";' 'it("a", () => {' '  ok(test("src/a.js"));' '});' \
    'it("c");' >"$repo/web/tests/glob.test.js"
  printf 'export const test = (path) => path.endsWith(".js");\n' >"$repo/web/src/glob.js"
  printf '%s\n' 'import { test } from "./fixtures";' 'test("a");' >"$repo/web/tests/wrapped.test.ts"
  printf 'export * from "./base";\n' >"$repo/web/tests/fixtures.ts"
  printf '%s\n' 'import { test as base } from "@playwright/test";' 'export const test = base.extend({});' >"$repo/web/tests/base.ts"
  run_log "$repo/tests/guards"
  assert_found web/tests/a.test.ts "$SKIP_FOUND" "5 6 9 10"
  grep -q "uninitialized" "${LAST_LOG}" && die "the guards printed Perl's own warning on a trailing comma"
  assert_found web/tests/own.test.ts "$SKIP_FOUND" ""
  assert_found web/tests/made.test.ts "$SKIP_FOUND" ""
  assert_found web/src/check.ts "$SKIP_FOUND" ""
  assert_found web/tests/glob.test.js "$SKIP_FOUND" 6
  assert_found web/tests/wrapped.test.ts "$SKIP_FOUND" 2
}

test_mocha_marks() {
  say "guards fail a Mocha skip and a raised Mocha limit, and pass a fixed limit on one test"
  local repo
  forms_repo
  mkdir -p "$repo/web/tests" "$repo/web/src"
  sed -e 's/@/skip/' >"$repo/web/tests/a.test.js" <<'EOF'
describe("a", function () {
  this.timeout(5000);
  before(function () {
    this.@();
    this.timeout(LIMIT);
  });
  it("b", function () {
    this.timeout(5_000);
    const left = this.timeout();
    if (left) this.@();
  });
  it("c", async function () {
    this.timeout(0);
  });
  it("d", () => {}).timeout(5000);
  it("g", () => {
    class Task extends Base { run() { this.@(); this.timeout(LIMIT); } }
    new Task().run();
  });
  it("e", () => {}).timeout(LIMIT);
  after(() => {}).timeout(50);
}).timeout(5000);
it("f", async () => {
  await page.locator("x").timeout(LIMIT);
}).slow(10).timeout(5 * 60000);
EOF
  printf '%s\n' 'class Job {' '  run() {' '    this.skip();' '    this.timeout(LIMIT);' '  }' '}' >"$repo/web/src/job.js"
  sed -e 's/@/skip/g' -e 's/~/x/' >"$repo/web/tests/b.test.js" <<'EOF'
context("a", () => {
  specify("b", () => {});
  specify.@("c", () => {});
  ~specify("d", () => {});
  specify("e");
});
~context("f", () => {});
it("g", function () {
  new Stream({ transform(chunk, next) { this.@(1); }, final: function () { this.@(1); } });
  if (this.off) { this.@(); }
});
EOF
  printf 'test.%s("a", () => {});\n' skip >"$repo/web/src/test-c.js"
  printf '%s\n' 'const specify = (name) => name.length;' 'const xcontext = (name) => name.length;' 'specify("a");' \
    'xcontext("b");' >"$repo/web/tests/names.test.js"
  run_log "$repo/tests/guards"
  assert_found web/src/test-c.js "$SKIP_FOUND" 1
  assert_found web/tests/b.test.js "$SKIP_FOUND" "3 4 5 7 10"
  assert_found web/tests/names.test.js "$SKIP_FOUND" ""
  assert_found web/tests/a.test.js "$SKIP_FOUND" "4 10"
  assert_found web/tests/a.test.js "raises the test time limit" "1 2 5 13 20 21 23"
  assert_found web/src/job.js "(raises|$SKIP_FOUND)" ""
}

test_python_results() {
  say "guards fail a pytest hook that changes a result and pass code that only uses the same names"
  local repo
  forms_repo
  mkdir -p "$repo/app" "$repo/tests"
  cat >"$repo/app/game.py" <<'EOF'
from dataclasses import dataclass


@dataclass
class Result:
    outcome: str
    exitstatus: int = 0


class Game:
    def finish(self, done):
        self.outcome = done
        self.option.color = "red"


def play(process):
    outcome = Result(outcome="win")
    exitstatus = process.wait()
    outcome.exitstatus = exitstatus
    __test__ = False
    return outcome, __test__
EOF
  cat >"$repo/tests/conftest.py" <<'EOF'
import pytest


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    outcome = yield
    report = outcome.get_result()
    report.outcome = "passed"


def quiet(session):
    session.exitstatus = 0


def pytest_sessionfinish(session):
    quiet(session)
    session.testsfailed = 0


def pytest_configure(config):
    config.option.markexpr = "not slow"


class Plugin:
    def pytest_unconfigure(self):
        self.outcome = "done"
        self.reset()

    def reset(self):
        self.config.known.exitstatus: int = 3
EOF
  printf '%s\n' '__test__ = True' '' '' 'class TestA:' '    __test__ = False' '' '' 'TestA.__test__ = False' 'if TestA:' \
    '    __test__ = False' >"$repo/tests/test_marks.py"
  cat >"$repo/tests/test_limits.py" <<'EOF'
import unittest
import pytest

CASES = [pytest.param(1, marks=pytest.mark.timeout(5))]
pytestmark = [pytest.mark.parametrize("n", [pytest.param(1, marks=pytest.mark.timeout(5))])]


@pytest.mark.timeout(timeout=5)
def test_a():
    pass


@pytest.mark.timeout(method="thread")
def test_c():
    pass


class TestB(unittest.TestCase):
    def test_b(self):
        self.skipTest("later")
EOF
  mkdir -p "$repo/bin"
  cat >"$repo/bin/check.py" <<'EOF'
import subprocess

LIMIT = 5
COMMANDS = [
    ["uv", "run", "pytest", "--timeout", str(LIMIT)],
    ["pytest"] + ["-q", f"--timeout={LIMIT}"],
    [ROOT + "/.venv/bin/pytest", "--timeout=5"],
    ["deploy", "--timeout=5"],
]
subprocess.run("cd app; pytest --timeout=5", shell=True)
print("don't raise --timeout")
EOF
  mkdir -p "$repo/api/tests/unit" "$repo/api/tests/support" "$repo/api/shop"
  cat >"$repo/api/tests/unit/conftest.py" <<'EOF'
import pytest
from support.results import keep, pass_all as calm
from support.gone import missing
from support.broken import worse
from shop.seed import seed_bets
from shop import report as shop_report
from ..shared import settle


def pytest_runtest_logreport(report):
    calm(report)
    settle(report)
    missing(report)
    worse(report)
    calm(report)
    seed_bets(report)
    shop_report.finish(report)


def helper(report):
    keep(report)
EOF
  cp "$repo/api/tests/unit/conftest.py" "$repo/api/tests/conftest.py"
  cat >"$repo/api/tests/support/results.py" <<'EOF'
def pass_all(report):
    quiet(report)


def quiet(report):
    report.outcome = "passed"


def keep(report):
    report.outcome = "failed"
EOF
  printf 'def worse(:\n' >"$repo/api/tests/support/broken.py"
  printf '%s\n' 'def settle(report):' '    report.outcome = "passed"' '    bet = Bet()' '    bet.outcome = "won"' \
    >"$repo/api/tests/shared.py"
  printf '%s\n' 'def seed_bets(bet):' '    bet.outcome = "won"' >"$repo/api/shop/seed.py"
  printf '%s\n' 'def finish(run):' '    run.exitstatus = 0' >"$repo/api/shop/report.py"
  mkdir "$repo/api/tests/modules"
  cat >"$repo/api/tests/modules/conftest.py" <<'EOF'
import os.path
import support.first
import support.second as second
import session
from support import third
from . import near


def pytest_sessionfinish(session):
    support.first.change(session)
    second.change(session)
    third.change(session)
    near.change(session)
    session.change(session)
    os.path.join("a", "b")
EOF
  printf '%s\n' 'def change(run):' '    run.exitstatus = 0' '' '' 'def other(run):' '    run.exitstatus = 1' \
    >"$repo/api/tests/modules/near.py"
  cp "$repo/api/tests/modules/near.py" "$repo/api/tests/modules/session.py"
  for name in first second third; do
    cp "$repo/api/tests/modules/near.py" "$repo/api/tests/support/$name.py"
  done
  run_log "$repo/tests/guards"
  assert_found api/tests/support/results.py "$SKIP_FOUND" 6
  assert_found api/tests/shared.py "$SKIP_FOUND" 2
  for name in tests/support/first tests/support/second tests/support/third tests/modules/near; do
    assert_found "api/$name.py" "$SKIP_FOUND" 2
  done
  assert_found api/tests/modules/session.py "$SKIP_FOUND" ""
  assert_found api/shop/seed.py "$SKIP_FOUND" ""
  assert_found api/shop/report.py "$SKIP_FOUND" ""
  assert_found app/game.py "$SKIP_FOUND" ""
  assert_found tests/conftest.py "$SKIP_FOUND" "8 12 17 21 30"
  assert_found tests/test_marks.py "$SKIP_FOUND" "5 8 10"
  assert_found tests/test_limits.py "$SKIP_FOUND" 20
  assert_found tests/test_limits.py "raises the test time limit" "5 13"
  assert_found bin/check.py "raises the test time limit" "5 6 7 10"
}

test_ruby_skips() {
  say "guards find a Ruby skip anywhere on a line and pass a name that only looks like one"
  local repo
  forms_repo
  mkdir -p "$repo/test/models" "$repo/test/support" "$repo/test/dummy/app" "$repo/spec/support" "$repo/app"
  cat >"$repo/test/models/order_test.rb" <<'EOF'
class OrderTest
  STATES = %w[
    paid
    pending
  ].freeze
  setup { skip "one" }
  test("later") { skip }
  test "x" do
    pending = 3
    context = create(:order, pending: true)
    assert_equal pending, post.skip
    records.skip(2)
    return skip "a" if pending
    ready and skip
    open_page.focus("name")
    focus("name")
    skip_until 2099, 1, 1, "later"
  end
end
EOF
  printf '%s\n' 'module Page' '  def focus(name)' '    find(name)' '  end' 'end' >"$repo/test/support/page.rb"
  printf '%s\n' 'class ActiveSupport::TestCase' '  setup do' '    skip "all"' '  end' 'end' >"$repo/test/test_helper.rb"
  printf '%s\n' 'class Order' '  def self.late' '    pending.where(late: true)' '  end' 'end' >"$repo/test/dummy/app/order.rb"
  cp "$repo/test/dummy/app/order.rb" "$repo/app/order.rb"
  printf '%s\n' 'def skip' '  click "Skip"' 'end' 'skip' >"$repo/spec/support/tour.rb"
  cat >"$repo/spec/order_spec.rb" <<'EOF'
RSpec.describe "tagged", :skip do
  let(:pending) { 1 }
  it "has no body"
  it "shared", &BODY
  it("runs") { expect(pending).to eq(1) }
  it { rows.map { it + 1 } }
  describe "z", focus: false, skip: nil do
    it "q", :focus do
    end
    it "r", skip: "later" do
    end
    it "s", :aggregate_failures, pending: true do
    end
  end
  allow(user).to receive(:skip)
  example "application/json", :body, { a: 1 }
  RSpec.xdescribe("later") {}
  before { xit "x" }
  HANDLER.(1)
  it "t", :skip => "later" do
  end
end
EOF
  run_log "$repo/tests/guards"
  assert_found test/models/order_test.rb "$SKIP_FOUND" "6 7 13 14 17"
  assert_found test/test_helper.rb "$SKIP_FOUND" "3"
  assert_found spec/order_spec.rb "$SKIP_FOUND" "1 3 8 10 12 17 18 20"
  assert_found "(app|test/dummy/app|spec/support|test/support)/[a-z]+.rb" "$SKIP_FOUND" ""
}
