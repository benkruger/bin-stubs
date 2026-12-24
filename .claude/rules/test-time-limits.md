---
paths:
  - "**/{test,tests,e2e,spec}/**"
  - "**/*{.test,.spec,_test,Tests}.*"
  - "**/*.{rs,xctestplan,xcscheme}"
  - "**/{package.json,pyproject.toml,Cargo.toml,vitest.config.*}"
---
# Test Time Limits

A suite runs on its runner's default time limit; make a slow test faster
instead.

## The Rule

- Set a time limit only on one test, as a positive plain number, the way
  its language's rules name; `tests/guards` or `bin/test` fails the rest.
<!-- audited: 0c3eb315ce82 -->
