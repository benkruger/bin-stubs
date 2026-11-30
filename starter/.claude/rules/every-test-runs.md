# Every Test Runs

Every test runs on every `bin/ci`; a test that cannot pass yet is fixed or
deleted.

## The Rule

- `bin/ci` fails while a test fails, so a test that cannot pass is fixed
  or deleted in the change that finds it failing. Trigger: a failing test.
- Every test runs unmarked and is expected to pass; `tests/guards` fails a
  line marking a test skipped, focused, todo or expected to fail. It scans
  every `.rs` file and each file `skip_pattern_of` classes as a test by its
  path, a Swift file under a folder whose name ends in `Tests` or named so
  included, and fails a line matching the pattern it picks: `SKIP_JS`
  (Vitest, Jest, node:test, Playwright), `SKIP_RUBY` (Minitest, RSpec),
  `SKIP_RUST` (cargo test) or `SKIP_SWIFT` (XCTest, Swift Testing,
  `ConditionTrait`, overrides that bypass a run). It also fails the JS
  marks `js-test-marks.md` states, the Python marks `python-test-marks.md`
  states, and in a Swift test file's `@Test(` or `@Suite(`, an argument
  before any `arguments:` that opens with `.disabled` or `.enabled`, bare or
  on `ConditionTrait`, which `swift_traits` reads across lines in the text
  `slash_scan` returns, with comments and string text blanked but a `\(…)`
  in a one-line, non-raw string kept. Trigger: any new or edited test,
  `.rs` or `.py` file.
- No runner setting, hook or config leaves a test or test target out of
  the run, as `test-collection.md` states. Trigger: any new or edited
  runner config, Python file or notebook.
<!-- audited: fa8a2f0fe900 -->
