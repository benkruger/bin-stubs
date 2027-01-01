---
paths:
  - "**/{app,bin,src,lib,test,tests}/**"
---
# Code Anti-Patterns

Write code this way.

## The Rule

- Hide whether a record exists with one status and body on every path.
- Write no nil check, fallback or rescue for a value that must be there;
  check outside input once, where it comes in.
- Fix a wrong value where it is made.
- Put the repo and branch in the name of a path or database two worktrees
  would share, and take a free port.
- Pass data explicitly, with no magic lookup.
- Pick a default record by a meaningful attribute, never the first or
  last.
- Keep a single-use lookup in a local variable, not a memoized method.
- When removing a call, trace the callee for hacks made for that caller
  and delete branches left unreachable.
- Store null for an absent optional, never an empty string to satisfy
  NOT NULL; fix the schema or give a real value.
<!-- audited: fcea162b65b2 -->
