---
paths:
  - "**/*.{ts,tsx,mts,cts}"
---
# TypeScript Patterns

Await, return or catch every promise.

## The Rule

- Drop a result that a newer request has replaced.
- Default with `??`.
- Make a `switch` on a union fail to compile when it misses a member.
- Derive a type from the value or type it mirrors.
<!-- audited: 65937c98d176 -->
