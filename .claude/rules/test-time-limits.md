# Test Time Limits

A suite runs on its runner's default time limit; make a slow test faster
instead.

## The Rule

- Set a time limit only as a positive plain number on one test: a JS test's
  own call or callback, or `pytest.mark.timeout(n)`. `tests/guards` fails
  the rest.
<!-- audited: 617690c6de9b -->
