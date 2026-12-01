# Full Coverage

Every source meets the full coverage bar its language's standards set;
`bin/test` fails a run below it.

## The Rule

- Never narrow coverage: start SimpleCov with
  `minimum_coverage line: 100, branch: 100` and no filter or `.simplecov`
  file, keep Xcode coverage on every target, and leave out Vitest's
  `ignoreClassMethods`; `tests/guards` fails the rest.
<!-- audited: dc3ac3c1b86b -->
