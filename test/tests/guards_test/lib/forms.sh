#!/usr/bin/env bash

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

test_vendored_files() {
  say "guards leave alone a vendored file an app serves or gives its tests, and no other"
  local repo name served=(web/public/lib/chart.js web/e2e/fixtures/chart.js public/chart.js)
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

test_ignored_output() {
  say "guards ask git which output folders the repo's own .gitignore leaves out"
  local repo shipped
  forms_repo
  shipped="$(cat "$repo/.gitignore")"
  assert_eq "$(unignored "$repo")" "" "with the lines bin/copy-list gives"
  printf '%s\n' "$shipped" | sed 's,/$,,' >"$repo/.gitignore"
  assert_eq "$(unignored "$repo")" "" "with no slash after a folder"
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
}
let slow: TimeLimitTrait = .timeLimit(.minutes(9))
EOF
  run_log "$repo/tests/guards"
  assert_found ios/Tests/QuizTests.swift "raises the test time limit" "3 6 9 15"
  assert_found ios/Tests/QuizTests.swift "$SKIP_FOUND" ""
}

test_clean_names() {
  say "guards pass a clean name that only looks like a focused test or a silenced lint"
  local repo
  forms_repo
  mkdir -p "$repo/web/tests" "$repo/core/src" "$repo/deep" "$repo/plain" "$repo/broken" "$repo/ios/Tests"
  cat >"$repo/web/tests/model.test.ts" <<'EOF'
await model.fit([1], () => 2);
model?.fit("a", done);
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
    >"$repo/deep/Cargo.toml"
  printf '[lints\n' >"$repo/broken/Cargo.toml"
  printf '%s\n' "#[case(read().ex""pect(1))]" "#[case(set.al""low(1))]" "fn a() {}" \
    "#[strum_discriminants(name(bad), al""low(dead_code))]" "#[cfg_attr(unix, cfg_attr(test, ex""pect(dead_code)))]" "struct B;" \
    >"$repo/core/src/lib.rs"
  printf '%s\n' '#[cfg(any(test, unix))]' '#[cfg(all(not(unix), test))]' '#[cfg_attr(not(test), no_std)]' \
    '#[cfg_attr(feature = "strict", deny(clippy::all))]' '#[cfg(feature = "clippy")]' 'fn a() { cfg!(feature = "clippy"); }' \
    "#[cfg(not(clip""py))]" "#[cfg(not(te""st))]" "#[cfg(all(unix, not(any(miri, te""st))))]" "fn b() { cfg!(clip""py); }" \
    >"$repo/core/src/hidden.rs"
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
  run_log "$repo/tests/guards"
  assert_found web/tests/model.test.ts "$SKIP_FOUND" ""
  assert_found web/fit.js "$SKIP_FOUND" ""
  assert_found web/tests/focus.test.js "$SKIP_FOUND" "1 2 3 4 5 6"
  assert_found "(core|plain)/Cargo.toml" "a lint level" ""
  assert_found deep/Cargo.toml "a lint level" "2 5"
  grep -q "^guards: broken/Cargo.toml: could not be read as TOML" "${LAST_LOG}" || die "a Cargo.toml nothing can read passed"
  assert_found core/src/lib.rs "a Rust attribute" "4 5"
  assert_found core/src/hidden.rs "a Rust attribute" "7 8 9 10"
  assert_found ios/Tests/SpyTests.swift "$SKIP_FOUND" "6 7 10 11"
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
  # flagged
RUN echo $((1 <<2))
EOF
  cp "$repo/kinds/Dockerfile" "$repo/kinds/web.Dockerfile"
  sed -e 's/@/\t/' >"$repo/kinds/Makefile" <<'EOF'
# flagged
all: build
@echo "#no" '\
# no'
@# flagged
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
E := a$$# flagged
ifdef A # flagged
else # flagged
endif # flagged
EOF
  cp "$repo/kinds/Makefile" "$repo/kinds/rules.mk"
  cat >"$repo/kinds/.env.example" <<'EOF'
# flagged
COLOR=#fff
URL=https://example.com/#top
  # flagged
PORT=3000 # flagged
SECRET="a#b" # flagged
NAME='it # is' # flagged
HOST=a#b
WORDS=one two	# flagged
SAID="a \" # b"
EMPTY= # read as a value by some
TEXT=say "a # b"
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
  for plant in index.html site.scss site.less Card.svelte Dockerfile web.Dockerfile Makefile rules.mk .env.example setup.cfg tox.ini \
    .editorconfig App.xcconfig .dockerignore bare.sh; do
    expected="$(grep -nE 'flagged|^#$' "$repo/kinds/$plant" | cut -d: -f1 | tr '\n' ' ')"
    assert_found "kinds/$plant" "a comment" "${expected% }"
  done
}

test_middleware_code() {
  say "guards pass middleware that shares a test's words, and find a skip in a fixture"
  local repo
  forms_repo
  mkdir "$repo/web"
  cat >"$repo/web/middleware.ts" <<'EOF'
app.use(async (ctx, next) => {
  if (ctx.skip) return;
  await next();
});
app.use((error, req, res, next) => {
  res.setTimeout(5000);
});
EOF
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
  test: { globals: true },
});
EOF
  printf '%s\n' 'export default {' '  webServer: { command: "serve", timeout: 120 * 1000 },' '  expect: { timeout: 10_000 },' '};' \
    >"$repo/web/playwright.config.ts"
  cat >"$repo/app/vitest.config.ts" <<'EOF'
export default mergeConfig(shared, defineConfig(() => ({
  test: {
    exclude: [...configDefaults.exclude, "e2e/**"],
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
  printf '%s\n' 'test("b");' >"$repo/web/src/check.ts"
  run_log "$repo/tests/guards"
  assert_found web/tests/a.test.ts "$SKIP_FOUND" "5 6 9 10"
  grep -q "uninitialized" "${LAST_LOG}" && die "the guards printed Perl's own warning on a trailing comma"
  assert_found web/src/check.ts "$SKIP_FOUND" ""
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
  if (this.off) { this.@(); }
});
EOF
  printf 'test.%s("a", () => {});\n' skip >"$repo/web/src/test-c.js"
  run_log "$repo/tests/guards"
  assert_found web/src/test-c.js "$SKIP_FOUND" 1
  assert_found web/tests/b.test.js "$SKIP_FOUND" "3 4 5 7 9"
  assert_found web/tests/a.test.js "$SKIP_FOUND" "4 10"
  assert_found web/tests/a.test.js "raises the test time limit" "1 2 5 13 16 17 19"
  assert_found web/src/job.js "(raises|$SKIP_FOUND)" ""
}
