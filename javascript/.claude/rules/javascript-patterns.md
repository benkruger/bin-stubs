---
paths:
  - "**/*.{js,mjs,cjs,jsx,html}"
---
# JavaScript Patterns

Await, return or catch every promise.

## The Rule

- Drop a result that a newer request has replaced.
- Default with `??`.
- Put each decision in a function that touches no page.
<!-- audited: fa17ab4a487a -->
