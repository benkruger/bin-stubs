---
paths:
  - "**/*.{ts,tsx,mts,cts}"
---
# TypeScript Tests

Each TypeScript source has a twin test, and Vitest measures all of it.

## The Rule

- Each source `src/<path>.ts` (any `.ts`, `.tsx`, `.mts` or `.cts` outside
  `tests/`, `e2e/` and build output) has its twin
  `tests/<path>.test.<ext>`; `bin/test` fails the rest.
- Vitest's coverage leaves out `ignoreClassMethods`; `tests/guards` fails
  it.
- A limit goes in the test's own call or callback.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 20d2c2943864 -->
