---
paths:
  - "**/.claude/rules/**"
  - "**/tests/{guards,run,lib/**}"
---
# Guard Tests

Every standard has a check `bin/ci` runs.

## The Rule

- A rule that states a standard on code lands in the same change as the
  check that fails it.
- A cap is set once in `tests/guards` and pinned in `tests/run`; change
  both together.
<!-- audited: 632d7100d4d9 -->
