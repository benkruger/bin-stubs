# Every Test Runs

Every test runs on every `bin/ci`; a test that cannot pass yet is fixed or
deleted.

## The Rule

- `bin/ci` fails while a test fails, so a test that cannot pass is fixed
  or deleted in the change that finds it failing. Trigger: a failing test.
- Every test runs unmarked and is expected to pass; `tests/guards` fails a
  line marking a test skipped, focused, todo or expected to fail, or
  leaving tests out of the run. It scans every `.rs` and `.py` file and
  each file `skip_pattern_of` classes as a test by its path, a Swift file
  under a folder whose name ends in `Tests` or named so included, and
  fails a line matching the pattern it picks: `SKIP_JS` (Vitest, Jest,
  node:test, Playwright), `SKIP_PY` (pytest, unittest), `SKIP_RUBY`
  (Minitest, RSpec), `SKIP_RUST` (cargo test) or `SKIP_SWIFT` (XCTest,
  Swift Testing, `ConditionTrait`, overrides that bypass a run). It also
  fails the JS marks `js-test-marks.md` states; a `.disabled` or
  `.enabled` member inside a Swift test file's `@Test(` or `@Suite(`
  arguments, which `swift_traits` reads across lines; and, in every `.py`,
  `.pyi` and `.ipynb` file and one with a Python shebang, a line
  `PYTEST_DESELECT` matches: a hook whose name holds `collect`,
  `pytest_deselected`, `pytest_runtest_protocol`, `pytest_runtest_call`,
  `pytest_runtestloop` or `pytest_pyfunc_call`, a write to a `config.option`
  member, `outcome`, `exitstatus`, `testsfailed` or `__test__`, `force_result`
  or `force_exception`. It fails any key in `PYTEST_COLLECTION`, whatever its
  value, quoting or `=` or `:` separator, in pytest's section, as a table,
  dotted or inline-table key, its header's quotes and comment ignored, of
  a `pyproject.toml`, `pytest.toml`, `.pytest.toml`, `pytest.ini`,
  `.pytest.ini`, `tox.ini` or `setup.cfg`: a key that sets which tests
  pytest collects. Trigger: any new or edited test, `.rs` file, Python
  file, notebook or pytest config.
- Every test target runs: `tests/guards` fails a `.xcscheme` or
  `.xctestplan` line matching `TEST_SELECTION_XCODE` (a skipped testable,
  skipped or selected tests or tags, a target that is not enabled), and a
  `Cargo.toml` line `cargo_test_targets` finds: `autotests` under
  `[package]`, `test` under `[lib]`, `[[bin]]` or `[[test]]`, or `harness`
  under `[[test]]`, set to `false` in a table, dotted key, inline table or
  array of them. Trigger: any new or edited scheme, test plan or `Cargo.toml`.
<!-- audited: 5bc0d50c50f0 -->
