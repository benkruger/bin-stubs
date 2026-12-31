---
paths:
  - "**/{test,tests,e2e,spec}/**"
  - "**/*{.test,.spec,_test,Tests}.*"
  - "**/*.{rs,xctestplan,xcscheme}"
  - "**/{package.json,pyproject.toml,Cargo.toml,vitest.config.*}"
---
# Every Test Runs

Every test runs on every `bin/ci` and passes; a test that cannot pass is
fixed or deleted in the change that finds it.

## The Rule

- `checks/bin/guards` or `bin/test` fails a skip, focus, todo or
  expected-fail mark, a test with no body, and a test or target left out of
  the run.
<!-- audited: ff28f1abb156 -->
