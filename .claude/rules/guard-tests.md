---
paths:
  - "**/.claude/rules/**"
  - "**/checks/bin/**"
---
# Guard Tests

Every standard a check can test has a check `bin/ci` runs.

## The Rule

- A rule that states such a standard lands in the same change as the
  check that fails it.
- Set a cap once, in `checks/bin/guards`.
<!-- audited: a54f8b9e9df0 -->
