---
paths:
  - "**/*.{rb,rake}"
---
# Rails Tests

Each Rails source has a twin test, and SimpleCov measures every file.

## The Rule

- `app/<path>.rb` twins `test/<path>_test.rb`, `lib/<path>.rb` twins
  `test/lib/<path>_test.rb`; tests under `test/integration`, `system`,
  `support`, `dummy` or `fixtures` are exempt; `bin/test` fails the rest.
- `test/test_helper.rb` starts SimpleCov before the app loads.
- SimpleCov has `minimum_coverage line: 100, branch: 100` and no filter or
  `.simplecov` file; `tests/guards` fails the rest.
- System tests run only under `bin/qa`.
<!-- audited: 5e4d693131da -->
