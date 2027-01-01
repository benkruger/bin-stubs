---
paths:
  - "**/{test,tests,e2e,spec}/**"
  - "**/*{.test,.spec,_test,Tests}.*"
---
# Testing Gotchas

A test proves real behavior through the public surface.

## The Rule

- When your change breaks a test, doubt the change before the test.
- Pass the code under test its data, clock and settings as arguments.
- Remove a test whose source stays only when another covers its behavior.
- When a page or behavior changes, update every test that targets it;
  no test pins a bug as the contract.
- Read a fixture's source before asserting on it; assert on no field it
  may leave empty.
- Read a private method's value from the public source it uses.
- Match how sibling tests assert the same concern before changing how
  one asserts.
- Rows roll back; files, queued jobs, globals and sequences do not:
  reset them in the suite's global teardown, not in each test.
<!-- audited: 35536f2933c6 -->
