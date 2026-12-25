# Full Coverage

A test runs every function, branch, case and loop in this repo's scripts;
`scripts_covered` fails the rest.

## The Rule

- Only remove lines from `test/untested`.
- Keep each coverage language's `bin/test` twin proving its green run holds
  the bar and `coverage_gap`'s plant fails `bin/ci`.
<!-- audited: 7595b1bd2bb8 -->
