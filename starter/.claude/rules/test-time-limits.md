# Test Time Limits

A suite runs on its runner's default time limit; a slow test gets faster,
and a JS or pytest limit on one test is a plain number.

## The Rule

- `tests/guards` fails each line `timeout_lines` finds: `TIMEOUT_FLAGS`
  (a flag, an `-o` or `--override-ini` value `timeout=` quoted or not,
  `PYTEST_TIMEOUT`) in a `bin/` script, `package.json`, `pyproject.toml`,
  `pytest.toml`, `.pytest.toml`, `pytest.ini`, `.pytest.ini`, `tox.ini` or
  `setup.cfg`; `testTimeout`, `hookTimeout` or `teardownTimeout` in
  `package.json` or any JS or TS file; a `timeout` key, quoted or
  not, set with `=` or `:`, as a table, dotted or inline-table key, in the
  `test` table of `bunfig.toml` or pytest's section of one of those pytest
  files; a `timeout` or `globalTimeout` key in a Playwright config; a
  `TIMEOUT_XCTESTPLAN` key in an `.xctestplan`; in any JS or TS file, a
  `jest.setTimeout`, `vi.setConfig`, `test.slow` or `test.describe.slow`
  call, `setDefaultTimeout` not right after a `.`, or a `test.setTimeout` or
  `testInfo.setTimeout` argument that is not a plain number; in a Swift
  test file `skip_pattern_of` classes (`every-test-runs.md`), an
  `executionTimeAllowance` assignment. `pytest_timeouts` fails, in every `.py`
  file, a `mark.timeout`, `mark` under any name it is imported or set as, bar
  one given a plain number as a `marks=` value, bare or in a list, or as a
  decorator alone on its line, among decorators only, on a `def`. Trigger:
  any new or edited test, test config, code file or `bin/` script.
- In a JS or TS file, `js_test_calls` fails a `timeout` key, shorthand or
  computed, in an object passed to a call or hook `js-test-marks.md`
  names, bar `extend`, unless set to a plain number outside a chain naming
  `describe`, `suite` or a name imported as one (a group); on each name
  that rule reads as a callback's second parameter, a `slow` or
  `setTimeout` read or destructured, bar a `setTimeout` call given a plain
  number in a test's own callback; and in a test call not ending in `.use`
  or `.step`, an argument between the first and the callback that is a
  lone run of word characters, `$` and dots, a plain number included, and
  a third argument unless it is a function, an object, a plain number
  outside a group, or such a lone run after a second argument that is not
  the callback. Trigger: any new or edited JS test.
- A test that times out is fixed or deleted as `every-test-runs.md` states,
  never given a limit the bullets above fail. Trigger: a test that times out.
<!-- audited: 12aea11b1bac -->
