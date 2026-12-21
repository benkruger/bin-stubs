---
paths:
  - "**/{test,tests,e2e,spec}/**"
  - "**/*{.test,.spec,_test,Tests}.*"
---
# Test Speed

`bin/ci` is never flaky: every test finishes well inside its time limit
on a busy machine.

## The Rule

- Speed a slow test up keeping every check; retry nothing and leave the
  code under test alone.
- Test a size limit by shrinking the limit and using a tiny in-memory
  file, never by building a big one.
<!-- audited: 3d20c2f42912 -->
