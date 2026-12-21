---
paths:
  - "**/.claude/rules/**"
  - "**/tests/{guards,run,lib/**}"
---
# Guard Tests

Every standard a check can test has a check `bin/ci` runs.

## The Rule

- A rule that states such a standard lands in the same change as the
  check that fails it.
- A cap is set once in `tests/guards` and pinned in `tests/run`; change
  both together.
<!-- audited: 75ceafbff67f -->
