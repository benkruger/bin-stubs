# Every Test Runs

Every test runs on every `bin/ci` and passes; a test that cannot pass is
fixed or deleted in the change that finds it.

## The Rule

- `tests/guards` fails a skip, focus, todo or expected-fail mark and a test
  or target left out of the run.
<!-- audited: 2ded729029bb -->
