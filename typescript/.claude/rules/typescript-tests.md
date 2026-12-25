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
- A link to a source of the same app gets no twin; `bin/test` fails a link
  to any other script.
- Vitest's coverage leaves out `ignoreClassMethods`; `tests/guards` fails
  it.
- A limit goes in the test's own call or callback.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 94c24fd99c9d -->
