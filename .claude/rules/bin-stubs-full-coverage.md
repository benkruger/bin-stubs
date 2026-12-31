# Full Coverage

A test runs every function, branch, case and loop in this repo's scripts;
`local/test/harness/run` fails the rest.

## The Rule

- Keep each coverage language's `bin/test` twin proving its green run holds
  the bar and `coverage_gap`'s plant fails `bin/ci`.
<!-- audited: f95933a05ebc -->
