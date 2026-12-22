---
paths:
  - "**/*.svelte"
  - "**/*.{js,ts}"
---
# Svelte Tests

Component tests run under Vitest and jsdom.

## The Rule

- Each `.svelte`, `.js` or `.ts` source has one twin: `tests/<path>.test.<ext>`,
  or beside it as `<name>.test.<ext>`; `Card.svelte` beside a `Card.js` takes
  `Card.svelte.test.<ext>`. `bin/test` fails the rest.
- A limit goes in the test's own call or callback.
- Stub storage with `vi.stubGlobal('localStorage', mock)`, its `getItem`,
  `setItem` and `removeItem` each a `vi.fn()`.
- Call `vi.restoreAllMocks()` before creating new mocks.
- Reset module state with `vi.mock()` factories, or `vi.resetModules()`
  and a dynamic `import()`.
- Assert that a wrapper component, as a modal, renders its content inside
  itself.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: ac1a89f8d6b0 -->
