#!/usr/bin/env bash

plant_skips() {
  local skips="$1" form
  mkdir -p "$skips/tests" "$skips/test" "$skips/src" "$skips/ios/Tests"
  form="test"
  form+=".only"
  printf '%s("a", () => {});\ntest("b", () => {});\n' "$form" >"$skips/a.test.ts"
  form="x"
  form+="it"
  printf '%s("a", () => {});\n' "$form" >"$skips/b.spec.js"
  form="@pytest.mark."
  form+="skip"
  printf 'import pytest\n\n\n%s\ndef test_a():\n    pass\n' "$form" >"$skips/tests/test_a.py"
  form="  sk"
  form+="ip"
  printf 'class ATest\n  def test_a\n%s\n  end\nend\n' "$form" >"$skips/test/a_test.rb"
  form="#[ign"
  form+="ore]"
  printf '%s\n#[test]\nfn a() {}\n' "$form" >"$skips/src/lib.rs"
  form="XCT"
  form+="Skip"
  printf 'func testA() throws {\n  throw %s("x")\n}\n' "$form" >"$skips/ios/Tests/ATests.swift"
  form="sk"
  form+="ip"
  printf 'test("a", { %s: true }, () => {});\nexpect(add({ %s: "buy milk" })).toEqual(1);\ntest("b", { %s: "later" }, () => {});\n' \
    "$form" "to""do" "to""do" >"$skips/c.test.ts"
  printf 'test("a", { %s: true }, () => {});\ntest(\n  "a long name",\n  { %s: true },\n  () => {},\n);\ntest("c", { %s: process.env.CI !== undefined }, () => {});\ntest("d", { %s: false }, () => {});\n' \
    "fa""ils" "$form" "$form" "$form" >"$skips/d.test.ts"
  printf 'test.%s("a", async () => {});\ntest("b", async () => {\n  test.%s();\n});\n' "fix""me" "fa""il" >"$skips/e.spec.ts"
  printf 'test("t", () => {\n  const t = { %s: "buy milk" };\n  expect(t.%s).toBe("buy milk");\n});\n' "to""do" "to""do" >"$skips/f.test.ts"
  printf '%s\n' 'test("a", async ({ page }, testInfo) => {' "  testInfo.$form();" "  testInfo.fix""me();" "  testInfo.fa""il();" '});' \
    'test("b", async ({ page }, info) => {' "  info?.$form();" "  info[\"fix""me\"]();" '});' "test(\"c\", ({ $form }) => {" "  $form();" '});' \
    "test(\"d\", (testContext) => testContext.to""do());" 'test("e", { ...later }, () => {});' 'test.use({ ...devices["Pixel 5"] });' \
    "test(\"f\", () => test.info().fa""il());" "test(\"g\", (done) => done.fa""il(new Error(\"x\")));" "beforeEach((context2) => context2.$form());" \
    'test("h", async ({ page }, testInfo) => expect(testInfo.title).toBe("h"));' 'test("i", () => {' '  const ti = test.info();' "  ti.fix""me();" '});' \
    "test(\"j\", (ctx) => ctx.$form());" >"$skips/g.spec.ts"
  sed -e "s/@S@/$form/g" -e "s/@F@/fix""me/g" -e "s/@X@/fa""il/g" >"$skips/h.spec.ts" <<'EOF'
test("a", async ({ page }, testInfo) => {
  const info = testInfo;
  info.@S@();
});
test("b", (testContext): void => testContext.@S@());
const run = async () => {};
test("c", { ...later }, run);
async function body({ @S@ }: TestContext): Promise<void> {
  await page.goto("/");
}
test("d", body);
test("e", async (tt) => {
  await tt.test("child", { @S@: true }, () => {});
});
test.for([1])("case %i", (n, { @S@ }) => {});
const gated = base.extend({
  gate: [async ({}, use, testInfo) => {
    testInfo.@S@();
    await use();
  }, { auto: true }],
});
aroundEach(async (runTest, { @S@ }) => {});
test("f", async ({ page }, testInfo) => {
  testInfo.expectedStatus = "failed";
});
test("g", ({ task }) => {
  task.fails = true;
});
function gate(info: TestInfo): void {
  info.@F@();
}
test("h", ({ ["@S@"]: s }) => {});
test("i", (testContext) => {
  const { task: { name }, @S@ } = testContext;
});
test("j", async ({ page }, testInfo) => (testInfo as TestInfo).@F@());
test("k", async ({ page }, testInfo) => testInfo!.@X@());
test("l", { tag: /\(/.source }, ({ @S@ }) => {});
test("m", process.env.CI ? { @S@: true } : {}, () => {});
test("n", { annotation: { type: "@S@" } }, () => {});
test("o", (...args) => args[0].@S@());
test.step("open", async () => {}, { ...stepOptions });
test("p", async ({ page, flags }: { page: Page; flags: { only: string[] } }) => {});
test("q", { tag: "@fast" }, (): void => {});
test.use({ ...devices["Pixel 5"] });
test("r", async ({ page }, testInfo) => expect(testInfo.status).toBe(testInfo.expectedStatus));
EOF
  sed -e "s/@S@/$form/g" -e "s/@F@/fix""me/g" >"$skips/j.spec.ts" <<'EOF'
import { test as base } from "@playwright/test";
const myTest = base.extend({});
myTest.@S@("a", () => {});
myTest("b", { @S@: true }, () => {});
it<LocalTestContext>("c", ({ @S@ }) => {});
test.for<[number]>([1])("d %i", (n, { @S@ }) => {});
const it2 = test.extend("gate", { auto: true }, async ({ @S@ }) => {});
test.use({ page: async ({ page }, use, testInfo) => { testInfo.@S@(); } });
const both = base.extend<{ f: (n: number) => number }>({ f: async ({}, use, testInfo) => testInfo.@F@() });
let shared;
test.beforeEach(async ({ page }, testInfo) => { shared = testInfo; });
test("e", async () => { shared.@S@(); });
class Gate { constructor(private readonly info: TestInfo) {} check() { this.info.@S@(); } }
test
  .@S@If(true)
  ("f", () => {});
test("g", { annotation: FLAKY }, () => {});
test("h", ({ task }) => { const { todo } = task.meta; });
for (const it of rows) { it.update({ @S@: true }); }
EOF
  sed -e "s/@S@/$form/g" >"$skips/k.test.tsx" <<'EOF'
type Mapper = <T>(value: T) => T;
test("a", ({ @S@ }) => {});
const pick = <T = number,>(v: T) => v;
test("b", ({ @S@ }) => {});
const keep = <const T,>(v: T) => v;
test("c", ({ @S@ }) => {});
EOF
  sed -e "s/@S@/$form/g" >"$skips/i.test.tsx" <<'EOF'
test('a', () => {
  render(<p>Don't</p>);
});
test('b', ({ @S@ }) => {});
EOF
  mkdir -p "$skips/rust" "$skips/ios/App.xcodeproj/xcshareddata/xcschemes"
  printf '%s\n' '[package]' 'name = "app"' 'autotests = false' '' '[lib]' 'test = false' '' '[[test]]' 'name = "it"' \
    'harness = false' '' '[[bench]]' 'name = "speed"' 'harness = false' >"$skips/rust/Cargo.toml"
  printf '%s\n' '<TestableReference skipped = "YES">' '<SkippedTests>' '<Test Identifier = "ATests/testA()"/>' \
    '</SkippedTests>' '<TestableReference skipped = "NO">' >"$skips/ios/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme"
  printf '%s\n' '{' '  "defaultOptions" : { "addressSanitizer" : { "enabled" : false } },' '  "testTargets" : [' '    {' \
    '      "enabled" : false,' '      "skippedTests" : ["ATests/testA()"],' '      "selectedTags" : ["fast"],' \
    '      "target" : { "name" : "AppTests" }' '    },' '    { "parallelizable" : false, "target" : { "name" : "OtherTests" } }' \
    '  ]' '}' >"$skips/ios/App.xctestplan"
  form="pend"
  form+="ing"
  printf 'class BTest\n  def test_b\n    %s = 1\n    assert_equal 1, %s\n  end\n\n  def test_c\n    %s "later"\n  end\nend\n' \
    "$form" "$form" "$form" >"$skips/test/b_test.rb"
  form=".dis"
  form+="abled"
  printf '@Test(%s("later")) func b() {}\nlet button = Button("x") {}%s(true)\n' "$form" "$form" >"$skips/ios/Tests/BTests.swift"
  mkdir -p "$skips/py" "$skips/py2" "$skips/py3"
  printf '[tool.pytest.ini_options]\nnorecursedirs = ["slow"]\n\n[tool.pytest]\npython_files = ["check_*.py"]\n' \
    >"$skips/py/pyproject.toml"
  printf '[pytest]\npython_functions = check_*\n' >"$skips/py/pytest.ini"
  printf '[pytest]\npython_files = ["check_*.py"]\n' >"$skips/py2/pytest.toml"
  printf '[pytest]\nnorecursedirs: slow\n' >"$skips/py2/.pytest.ini"
  printf '[tool."pytest".ini_options]\n"python_classes" = ["Check"]\n' >"$skips/py3/pyproject.toml"
  printf '[pytest]\npython_functions = ["check_*"]\n' >"$skips/py3/.pytest.toml"
  mkdir -p "$skips/plugin"
  printf '%s\n' 'def pytest_collection_modifyitems(items):' '    items[:] = [i for i in items if "slow" not in i.nodeid]' \
    >"$skips/plugin/deselect.py"
  printf '%s\n' 'def pytest_pyfunc_call(pyfuncitem):' '    return True' '' '' 'def pytest_configure(config):' \
    '    config.addinivalue_line("markers", "fast")' >"$skips/tests/conftest.py"
  printf '%s\n' 'import pytest' 'def pytest_runtestloop(session):' '    return True' 'def pytest_configure(config):' \
    '    config.option.markexpr = "not slow"' 'def pytest_sessionfinish(session):' '    session.exitstatus = 0' \
    '__test__ = False' 'def pytest_runtest_setup(item):' "    pytest.sk""ip(\"later\")" 'def check(report):' \
    '    return report.outcome == "passed"' >"$skips/plugin/outcome.py"
  sed -e "s/@S@/sk""ip/g" >"$skips/tests/test_more.py" <<'EOF'
import pytest as pt
from unittest import @S@If as si
from _pytest.outcomes import @S@ as later2
from pytest import (
    mark as m,
)

later = pt.@S@


@si(True, "later")
def test_a():
    pass


def test_b():
    later("later")


def test_c():
    raise pt.@S@.Exception("later")


def test_d():
    later2("later")


@m.@S@if(True, reason="later")
def test_e():
    assert "mark.@S@" != "@S@"
EOF
  printf '%s\n' 'import re' '' 'DIGITS = re.compile("\d+")' '' '' 'def root(node):' '    while node.parent:' \
    '        node = node.parent' '    return node' >"$skips/tests/escapes.py"
  mkdir -p "$skips/ios/MyAppTests"
  cat >"$skips/ios/MyAppTests/FlagTests.swift" <<'EOF'
@Test(
  "every flag state round-trips",
  arguments: [FlagState.enabled, .disabled]
)
func roundTrips(state: FlagState) {}
@Test(arguments: [Flag.enabled]) func one(flag: Flag) {}
@Test("gated", ConditionTrait.disabled("later")) func gated() {}
EOF
  mkdir -p "$skips/ios/MyAppTests"
  sed -e "s/@D@/$form/g" -e "s/@E@/.en""abled/g" -e "s/@X@/XCT""Skip/g" >"$skips/ios/MyAppTests/LoginTest.swift" <<'EOF'
func testA() throws {
  throw @X@("x")
}
@Test(
  "logs in",
  @D@("later")
)
func login() {}
@Test(@D@(
  "wrapped"
))
func wrapped() {}
@Test(@E@(if: false))
func gated() {}
let other = view@D@(isLoading)
@Test(@D@ { true })
func closure() {}
#expect(state == @D@("offline"))
final class Bypass: XCTestCase { override func invokeTest() {} }
EOF
  sed -e "s/@D@/$form/g" >"$skips/ios/MyAppTests/SmileTests.swift" <<'EOF'
@Test(
  "smile :)",
  @D@("later")
)
func smile() {}
@Test(
  "count \(String("a)")) items",
  @D@("x")
)
func count() {}
@Test(
  #"raw ) "q" text"#,
  @D@("y")
)
func raw() {}
@Test("open ( paren", @D@("z")) func open() {}
EOF
}

check_skips() {
  local msg line
  for msg in a.test.ts:1 b.spec.js:1 tests/test_a.py:4 test/a_test.rb:3 src/lib.rs:1 ios/Tests/ATests.swift:2 \
    c.test.ts:1 c.test.ts:3 test/b_test.rb:8 ios/Tests/BTests.swift:1 d.test.ts:1 d.test.ts:4 d.test.ts:7 \
    e.spec.ts:1 e.spec.ts:3 g.spec.ts:2 g.spec.ts:3 g.spec.ts:4 g.spec.ts:7 g.spec.ts:8 g.spec.ts:10 g.spec.ts:13 \
    g.spec.ts:14 g.spec.ts:16 g.spec.ts:18 g.spec.ts:22; do
    grep -qF "skips/$msg: a test that does not run" "${LAST_LOG}" || die "a test that does not run was not caught: $msg"
  done
  [ "$(grep -cF "skips/g.spec.ts:24: a test that does not run" "${LAST_LOG}")" -eq 1 ] ||
    die "a skip both JS scans catch was not reported once"
  for line in 3 5 7 8 13 15 18 22 24 27 30 32 34 36 37 38 39 40 41; do
    grep -qF "skips/h.spec.ts:$line: a test that does not run" "${LAST_LOG}" ||
      die "a JS test that does not run was not caught on h.spec.ts line $line"
  done
  for line in 42 43 44 45 46; do
    if grep -qF "skips/h.spec.ts:$line:" "${LAST_LOG}"; then
      die "a JS test that runs was flagged on h.spec.ts line $line"
    fi
  done
  grep -qF "skips/i.test.tsx:4: a test that does not run" "${LAST_LOG}" || die "JSX text hid a later JS skip"
  for line in 3 4 5 6 7 8 9 12 13 14 17; do
    grep -qF "skips/j.spec.ts:$line: a test that does not run" "${LAST_LOG}" ||
      die "a JS test that does not run was not caught on j.spec.ts line $line"
  done
  for line in 18 19; do
    if grep -qF "skips/j.spec.ts:$line:" "${LAST_LOG}"; then
      die "JS code that is not a skip was flagged on j.spec.ts line $line"
    fi
  done
  for line in 2 4 6; do
    grep -qF "skips/k.test.tsx:$line: a test that does not run" "${LAST_LOG}" ||
      die "a TSX generic type hid a later JS skip on k.test.tsx line $line"
  done
  for line in 2 6 9 13; do
    grep -qF "skips/ios/MyAppTests/LoginTest.swift:$line: a test that does not run" "${LAST_LOG}" ||
      die "a Swift test that does not run was not caught on LoginTest.swift line $line"
  done
  [ "$(grep -cF "skips/ios/MyAppTests/LoginTest.swift:9: a test that does not run" "${LAST_LOG}")" -eq 1 ] ||
    die "a Swift skip both scans catch was not reported once"
  grep -qF "skips/ios/MyAppTests/LoginTest.swift:15:" "${LAST_LOG}" && die "a SwiftUI disabled modifier was flagged"
  for line in 16 19; do
    grep -qF "skips/ios/MyAppTests/LoginTest.swift:$line: a test that does not run" "${LAST_LOG}" ||
      die "a Swift test that does not run was not caught on LoginTest.swift line $line"
  done
  grep -qF "skips/ios/MyAppTests/LoginTest.swift:18:" "${LAST_LOG}" && die "a Swift enum case in an assertion was flagged"
  for line in 3 8 13; do
    grep -qF "skips/ios/MyAppTests/SmileTests.swift:$line: a test that does not run" "${LAST_LOG}" ||
      die "a parenthesis in a Swift string hid a trait on SmileTests.swift line $line"
  done
  [ "$(grep -cF "skips/ios/MyAppTests/SmileTests.swift:16: a test that does not run" "${LAST_LOG}")" -eq 1 ] ||
    die "a parenthesis in a Swift string reported a trait twice"
  for line in 2 5 7 8 10; do
    grep -qF "skips/plugin/outcome.py:$line: a test that does not run" "${LAST_LOG}" ||
      die "a pytest hook or setting that drops or passes tests was not caught on outcome.py line $line"
  done
  for line in 4 6 11 12; do
    grep -qF "skips/plugin/outcome.py:$line:" "${LAST_LOG}" && die "pytest code that keeps every test was flagged on outcome.py line $line"
  done
  for line in 8 11 17 21 25 28; do
    grep -qF "skips/tests/test_more.py:$line: a test that does not run" "${LAST_LOG}" ||
      die "an aliased Python skip was not caught on test_more.py line $line"
  done
  for line in 1 2 3 4 5 6 30; do
    grep -qF "skips/tests/test_more.py:$line:" "${LAST_LOG}" && die "Python code that is not a skip was flagged on test_more.py line $line"
  done
  grep -qF "tests/escapes.py" "${LAST_LOG}" && die "a Python parse warning failed the guards"
  for line in 1 3 6; do
    grep -qF "skips/ios/MyAppTests/FlagTests.swift:$line:" "${LAST_LOG}" && die "a Swift test argument was flagged on line $line"
  done
  grep -qF "skips/ios/MyAppTests/FlagTests.swift:7: a test that does not run" "${LAST_LOG}" ||
    die "a ConditionTrait.disabled trait was not caught"
  for msg in plugin/deselect.py:1 tests/conftest.py:1; do
    grep -qF "skips/$msg: a test that does not run" "${LAST_LOG}" || die "a pytest hook that drops tests passed: $msg"
  done
  grep -qF "skips/tests/conftest.py:5:" "${LAST_LOG}" && die "a pytest hook that keeps every test was flagged"
  for msg in a.test.ts:2 c.test.ts:2 test/b_test.rb:3 test/b_test.rb:4 ios/Tests/BTests.swift:2 d.test.ts:8 f.test.ts \
    g.spec.ts:11 g.spec.ts:15 g.spec.ts:17 g.spec.ts:19; do
    if grep -qF "skips/$msg:" "${LAST_LOG}"; then
      die "a test that runs was flagged: $msg"
    fi
  done
  for msg in rust/Cargo.toml:3 rust/Cargo.toml:6 rust/Cargo.toml:10 ios/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme:1 \
    ios/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme:2; do
    grep -qF "skips/$msg: leaves tests out of the run" "${LAST_LOG}" || die "a test left out of the run was not caught: $msg"
  done
  assert_eq "$(sed -n 's/^guards: skips\/ios\/App.xctestplan: test target \(.*\), which leaves tests out.*/\1/p' "${LAST_LOG}" |
    sort | tr '\n' ',')" "AppTests sets enabled to false,AppTests sets selectedTags,AppTests sets skippedTests," "test plan settings reported"
  for msg in rust/Cargo.toml:14 ios/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme:5; do
    if grep -qF "skips/$msg:" "${LAST_LOG}"; then
      die "a setting that runs its tests was flagged: $msg"
    fi
  done
  for msg in py/pyproject.toml:2 py/pyproject.toml:5 py/pytest.ini:2 py2/pytest.toml:2 py2/.pytest.ini:2 \
    py3/pyproject.toml:2 py3/.pytest.toml:2; do
    grep -qF "skips/$msg: leaves test files out of pytest's collection" "${LAST_LOG}" ||
      die "a pytest setting that narrows collection was not caught: $msg"
  done
  return 0
}

plant_timeouts() {
  local slow="$1"
  mkdir -p "$slow/bin/_typescript" "$slow/tests" "$slow/ios/Tests" "$slow/bin/_javascript" "$slow/bin/_python"
  printf 'vitest run --testTimeout 60000\n' >"$slow/bin/_typescript/test"
  printf 'vitest run --hookTimeout 60000\nvitest run --teardownTimeout 60000\n' >"$slow/bin/_javascript/test"
  printf 'uv run pytest -o timeout=600\nuv run pytest --override-ini=timeout=600\nuv run pytest -o "timeout=600"\nuv run pytest -o %s\nPYTEST_TIMEOUT=600 uv run pytest\n' \
    "'timeout=600'" >"$slow/bin/_python/test"
  printf '{ "jest": { "testTimeout": 60000 } }\n' >"$slow/package.json"
  printf 'export default { test: { testTimeout: 60000 } };\n' >"$slow/vitest.config.ts"
  printf '[test]\ntimeout = 60000\n' >"$slow/bunfig.toml"
  printf '[tool.pytest.ini_options]\ntimeout = 60\n' >"$slow/pyproject.toml"
  mkdir -p "$slow/native" "$slow/toml" "$slow/quoted" "$slow/e2e" "$slow/src"
  printf '[tool.pytest]\ntimeout = 60\n' >"$slow/native/pyproject.toml"
  printf '[pytest]\ntimeout = 600\n' >"$slow/toml/pytest.toml"
  printf '[pytest]\ntimeout: 600\n' >"$slow/toml/.pytest.ini"
  printf '[pytest]\ntimeout = 600\n' >"$slow/quoted/.pytest.toml"
  printf "[tool.'pytest'.ini_options]\n'timeout' = 60\n" >"$slow/quoted/pyproject.toml"
  printf 'test("a", () => {}, { timeout: 10_000 });\nvi.setConfig({ testTimeout: 60000 });\ntest("b", () => {}, { timeout: 2 * 60000 });\n' >"$slow/a.test.ts"
  printf '[pytest]\naddopts = --timeout=60\n' >"$slow/pytest.ini"
  printf '%s\n' 'test("c", () => {}, 10 * 60_000);' 'test("d", () => {}, 5_000);' 'test("e", { retry: 1 }, handler);' \
    'test("f", async () => {' '  await run();' '}, LIMIT);' >"$slow/b.test.ts"
  printf 'import pytest\n\n\n@pytest.mark.timeout(10)\ndef test_a():\n    pass\n\n\n@pytest.mark.timeout(LIMIT)\ndef test_b():\n    pass\n' >"$slow/tests/test_slow.py"
  printf '%s\n' 'import pytest' '' '' '@pytest.mark.timeout(0.5)' 'def test_half():' '    pass' '' '' \
    '@pytest.mark.timeout(timeout=2)' 'def test_keyword():' '    pass' '' '' '@pytest.mark.timeout(1e309)' \
    'def test_endless():' '    pass' '' '' '@pytest.mark.timeout(2.5, method="thread")' 'def test_method():' '    pass' \
    '' '' '@pytest.mark.timeout(0.0)' 'def test_zero():' '    pass' '' '' '@pytest.mark.timeout(True)' \
    'def test_bool():' '    pass' '' '' "@pytest.mark.timeout(1$(printf '0%.0s' {1..400}))" 'def test_huge():' \
    '    pass' >"$slow/tests/test_float.py"
  printf '%s\n' 'import pytest' '' \
    'pytestmark = pytest.mark.parametrize("x", [pytest.param(1, marks=pytest.mark.timeout(0.5))])' '' '' \
    '@pytest.mark.parametrize("y", [pytest.param(1, marks=[pytest.mark.timeout(timeout=0.5)])])' 'class TestGroup:' \
    '    def test_a(self, x, y):' '        pass' '' '' \
    '@pytest.fixture(autouse=True, params=[pytest.param(None, marks=pytest.mark.timeout(0.5))])' 'def slow(request):' \
    '    return request.param' '' '' '@pytest.mark.parametrize("z", [pytest.param(1, marks=pytest.mark.timeout(0.5))])' \
    'def test_b(z):' '    pass' >"$slow/tests/test_reach.py"
  printf 'final class SlowTests: XCTestCase {\n  override func setUp() { executionTimeAllowance = 600 }\n}\n' >"$slow/ios/Tests/SlowTests.swift"
  printf '%s\n' 'import pytest' 'from pytest import mark' 'LIMIT = 600' 'pytestmark = pytest.mark.timeout(LIMIT)' \
    'pytestmark = [pytest.mark.timeout(600)]' '' '' '@mark.timeout(LIMIT)' 'def test_a():' '    pass' '' '' \
    '@pytest.mark.timeout(10)' 'class TestGroup:' '    def test_b(self):' '        pass' '' '' '@pytest.mark.timeout(5)' \
    '@pytest.mark.parametrize("x", [1])' 'def test_c(x):' '    pass' 'slow = pytest.mark.timeout(30)' >"$slow/tests/test_group.py"
  printf '%s\n' 'from pytest import mark as m' 'import pytest' 'pytestmark = m.timeout(600)' '' '' '@pytest.mark.timeout(5)' \
    '@pytest.mark.parametrize(' '    "x",' '    [1, 2],' ')' 'def test_c(x):' '    pass' '' '' \
    '@pytest.mark.parametrize("x", [pytest.param(1, marks=pytest.mark.timeout(5)), 2])' 'def test_d(x):' '    pass' '' '' \
    'class TestGroup:' '    pass' '' '' '@pytest.mark.timeout(600)(TestGroup) and (lambda f: f)' 'def helper():' '    pass' \
    >"$slow/tests/test_alias.py"
  printf '%s\n' 'import { describe as group } from "vitest";' 'const timeout = 600_000;' \
    'group("g", { timeout: 600_000 }, () => {});' 'group("h", () => {}, 600_000);' 'describe("s", { timeout }, () => {});' \
    'describe("c", { ["timeout"]: 600_000 }, () => {});' 'test("t", { timeout }, () => {});' \
    'test("u", { timeout: 5_000 }, () => {});' >"$slow/alias.test.ts"
  printf '%s\n' 'test.describe.configure({ timeout: 600_000 });' 'describe("group", { timeout: 600_000 }, () => {});' \
    'describe("third", () => {}, 600_000);' 'test("one", () => {}, 5000);' >"$slow/group.test.ts"
  printf 'vi.setConfig({ testTimeout: 600_000 });\n' >"$slow/vitest.setup.ts"
  printf '%s\n' 'export const test = base.extend({' \
    '  gate: [async ({}, use, testInfo) => { testInfo.setTimeout(600_000); await use(); }, { auto: true }],' '});' \
    'test.beforeEach(async ({ page }, testInfo) => { testInfo.setTimeout(600_000); });' 'test.info().slow();' \
    >"$slow/e2e/fixtures.ts"
  printf 'export default { test: { testTimeout: 60_000 } };\n' >"$slow/vitest.shared.ts"
  printf 'import { setDefaultTimeout as limit } from "bun:test";\n' >"$slow/bun.test.ts"
  printf 'await page.setDefaultTimeout(10_000);\n' >"$slow/src/scraper.ts"
  printf 'jest.setTimeout(600000);\n' >"$slow/jest.setup.js"
  printf '%s\n' 'test("a", async ({ page }, testInfo) => {' '  testInfo.slow();' '  testInfo.setTimeout(testInfo.timeout + 30000);' \
    '  testInfo.setTimeout(5000);' '});' 'test("b", async () => {' '  test.info().slow();' '  test.info().setTimeout(LIMIT);' \
    '  const { slow } = test.info();' '});' >"$slow/e2e/slow.spec.ts"
  printf '{ "defaultOptions": { "defaultTestExecutionTimeAllowance": 600 } }\n' >"$slow/App.xctestplan"
  printf '%s\n' 'beforeEach(() => {}, LONG);' 'beforeAll(() => {}, 5_000);' \
    'test.beforeEach(() => { test.info().setTimeout(600_000); });' 'const setup = test.extend({});' 'setup.slow();' \
    'setup.setTimeout(LONG);' 'test("a", { annotation: { type: "slow" } }, () => {});' \
    'test("b", () => { test.info().setTimeout(5_000); });' >"$slow/e2e/limits.spec.ts"
  printf '%s\n' 'import pytest' 'from pytest import (' '    mark as mk,' ')' '' 'm1 = pytest.mark' 'm2 = m1' 'm3: object = mk' \
    'marks = [pytest.mark.timeout(600)]' 'pytestmark = marks' '' '' '@m2.timeout(600)' 'class TestSlow:' '    pass' '' '' \
    '@m3.timeout(600, method="thread")' 'def test_a():' '    pass' '' '' '@mk.timeout(5)' 'def test_b():' \
    '    assert "pytest.mark.timeout(600)"' '' '' '@mk.timeout(0)' 'def test_c():' '    pass' >"$slow/tests/test_marks.py"
  printf '%s\n' 'async function checkout({ page }) {' '  test.setTimeout(60000);' '}' 'test("checkout", checkout);' \
    'test("zero", async () => {' '  test.setTimeout(0);' '});' 'test("off", { timeout: 0 }, () => {});' \
    'test("never", () => {}, 0);' >"$slow/e2e/declared.spec.ts"
  printf 'def test_a(:\n    pass\n' >"$slow/tests/test_broken.py"
}

check_timeouts() {
  local msg
  for msg in bin/_typescript/test:1 bin/_javascript/test:1 bin/_javascript/test:2 bin/_python/test:1 bin/_python/test:2 \
    bin/_python/test:3 bin/_python/test:4 bin/_python/test:5 package.json:1 vitest.config.ts:1 bunfig.toml:2 pyproject.toml:2 native/pyproject.toml:2 \
    pytest.ini:2 a.test.ts:2 a.test.ts:3 tests/test_slow.py:9 ios/Tests/SlowTests.swift:2 App.xctestplan:1 \
    toml/pytest.toml:2 toml/.pytest.ini:2 quoted/.pytest.toml:2 quoted/pyproject.toml:2 b.test.ts:1 b.test.ts:6 \
    vitest.setup.ts:1 jest.setup.js:1 e2e/slow.spec.ts:2 e2e/slow.spec.ts:3 e2e/slow.spec.ts:7 e2e/slow.spec.ts:8 \
    e2e/slow.spec.ts:9 tests/test_group.py:4 tests/test_group.py:5 tests/test_group.py:8 tests/test_group.py:13 \
    tests/test_group.py:23 group.test.ts:1 group.test.ts:2 group.test.ts:3 e2e/fixtures.ts:2 e2e/fixtures.ts:4 \
    e2e/fixtures.ts:5 vitest.shared.ts:1 bun.test.ts:1 tests/test_alias.py:3 tests/test_alias.py:24 alias.test.ts:3 \
    alias.test.ts:4 alias.test.ts:5 alias.test.ts:6 alias.test.ts:7 e2e/limits.spec.ts:1 e2e/limits.spec.ts:3 \
    e2e/limits.spec.ts:5 e2e/limits.spec.ts:6 e2e/limits.spec.ts:7 tests/test_marks.py:9 tests/test_marks.py:13 \
    tests/test_marks.py:18 tests/test_marks.py:28 e2e/declared.spec.ts:6 e2e/declared.spec.ts:8 e2e/declared.spec.ts:9 \
    tests/test_float.py:14 tests/test_float.py:19 tests/test_float.py:24 tests/test_float.py:29 \
    tests/test_reach.py:3 tests/test_reach.py:6 tests/test_reach.py:12; do
    grep -qF "timeouts/$msg: raises the test time limit" "${LAST_LOG}" || die "a raised time limit was not caught: $msg"
  done
  grep -qE "timeouts/tests/test_broken.py:1: Python [0-9.]+ \([^)]*\) cannot parse it" "${LAST_LOG}" ||
    die "a Python file the guards cannot parse passed"
  [ "$(grep -cF "timeouts/e2e/slow.spec.ts:3: raises" "${LAST_LOG}")" -eq 1 ] ||
    die "a time limit both scans catch was not reported once"
  for msg in a.test.ts:1 tests/test_slow.py:4 b.test.ts:2 b.test.ts:3 e2e/slow.spec.ts:4 tests/test_group.py:19 group.test.ts:4 \
    src/scraper.ts:1 tests/test_alias.py:6 tests/test_alias.py:15 alias.test.ts:2 alias.test.ts:8 e2e/limits.spec.ts:2 \
    e2e/limits.spec.ts:8 tests/test_marks.py:6 tests/test_marks.py:23 tests/test_marks.py:25 e2e/declared.spec.ts:2 \
    tests/test_float.py:4 tests/test_float.py:9 tests/test_float.py:34 tests/test_reach.py:17; do
    if grep -qF "timeouts/$msg:" "${LAST_LOG}"; then
      die "a fixed time limit on one test was flagged: $msg"
    fi
  done
  return 0
}
