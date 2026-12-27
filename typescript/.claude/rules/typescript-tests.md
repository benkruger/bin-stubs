---
paths:
  - "**/*.{ts,tsx,mts,cts,js,jsx,mjs,cjs}"
---
# TypeScript Tests

Each TypeScript source has a twin test, and Vitest measures all of it.

## The Rule

- Each source `src/<path>.ts` (any TypeScript or JavaScript file outside
  `tests/`, `e2e/` and build output, bar what `is_node_setting` names, as
  `vite.config.ts`) has its twin `tests/<path>.test.<ext>`; `bin/test`
  fails the rest.
- A limit goes in the test's own call or callback.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 424539539f3d -->
