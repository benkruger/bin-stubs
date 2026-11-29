# Every Test Runs

Every test runs on every `bin/ci`; a test that cannot pass yet is fixed or
deleted.

## The Rule

- `bin/ci` fails while a test fails, so a test that cannot pass is fixed
  or deleted in the change that finds it failing. Trigger: a failing test.
- Every test runs unmarked and is expected to pass; `tests/guards` fails a
  line marking a test skipped, focused, todo or expected to fail. It scans
  every `.rs` and `.py` file and each file `skip_pattern_of` classes as a
  test by its path, a Swift file under a folder whose name ends in `Tests`
  or named so included, and fails a line matching the pattern it picks:
  `SKIP_JS` (Vitest, Jest, node:test, Playwright), `SKIP_PY` (pytest,
  unittest), `SKIP_RUBY` (Minitest, RSpec), `SKIP_RUST` (cargo test) or
  `SKIP_SWIFT` (XCTest, Swift Testing, `ConditionTrait`, overrides that
  bypass a run). It also fails the JS marks `js-test-marks.md` states, and
  a `.disabled` or `.enabled` member inside a Swift test file's `@Test(`
  or `@Suite(` arguments, which `swift_traits` reads across lines.
  Trigger: any new or edited test, `.rs` or `.py` file.
- No runner setting, hook or config leaves a test or test target out of
  the run, as `test-collection.md` states. Trigger: any new or edited
  runner config, Python file or notebook.
<!-- audited: e5f62f20dc21 -->
