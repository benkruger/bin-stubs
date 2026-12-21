---
paths:
  - "**/{app,src,lib,test,tests}/**"
---
# Code Anti-Patterns

Write code this way.

## The Rule

- Hide whether a record exists with one status and body on every path.
- Guard nothing a domain invariant already prevents.
- Pass data explicitly, with no magic lookup.
- Pick a default record by a meaningful attribute, never the first or
  last.
- Keep a single-use lookup in a local variable, not a memoized method.
- When removing a call, trace the callee for hacks made for that caller
  and delete branches left unreachable.
- Store null for an absent optional, never an empty string to satisfy
  NOT NULL; fix the schema or give a real value.
<!-- audited: 19e66c1e53ab -->
