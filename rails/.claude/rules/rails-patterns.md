---
paths:
  - "**/*.{rb,rake,erb}"
---
# Rails Patterns

Let each query return only what this user may see.

## The Rule

- Find a record by an outside id through its owner's association.
- Re-assert each invariant filter (tenancy, active, visibility) on every
  branch of an `.or`.
- Scope child lookups and lists to active parents.
<!-- audited: 22514ed33c20 -->
