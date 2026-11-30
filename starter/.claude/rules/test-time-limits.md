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
  `testInfo.setTimeout` argument that is not a positive plain number; in a
  Swift test file `skip_pattern_of` classes (`every-test-runs.md`), an
  `executionTimeAllowance` assignment. `python_marks` fails, in every `.py`
  file, a name or attribute that reads as `pytest.mark.timeout`, as
  `python-test-marks.md` reads names, bar one called with one positive
  integer literal and no keyword as a `def`'s decorator or a `marks=`
  keyword's value, bare or in a list or tuple. Trigger: any new or edited
  test, test config, code file or `bin/` script.
- In a JS or TS file, `js_test_calls` also holds the time limits on JS
  tests, hooks and groups as `js-time-limits.md` states. Trigger: any new
  or edited JS or TS file.
- A test that times out is fixed or deleted as `every-test-runs.md` states,
  never given a limit this rule or `js-time-limits.md` fails. Trigger: a test
  that times out.
<!-- audited: cca9074dae81 -->
