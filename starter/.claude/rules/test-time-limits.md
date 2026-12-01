# Test Time Limits

A suite runs on its runner's default time limit; make a slow test faster
instead.

## The Rule

- Never set a time limit in a runner flag, config, hook or group. The one
  limit allowed is a positive plain number on one test: a JS test's own call
  or callback, or `pytest.mark.timeout(n)`. `tests/guards` fails the rest.
<!-- audited: e633eff0a03c -->
