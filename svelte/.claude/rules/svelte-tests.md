---
paths:
  - "**/*.svelte"
  - "**/*.{js,ts}"
---
# Svelte Tests

Component tests run under Vitest and jsdom.

## The Rule

- Each `.svelte`, `.js` or `.ts` source, bar what `is_node_setting` names, as
  `vite.config.js`, needs a twin: `tests/<path>.test.<ext>` (or `.spec.`),
  or `<name>.test.<ext>` beside it; `Card.svelte` beside a `Card.js` takes
  `Card.svelte.test.<ext>`. `bin/test` fails a source without one.
- A link to a source of the same app gets no twin; `bin/test` fails a link
  to any other script.
- A limit goes in the test's own call or callback.
- Stub storage with `vi.stubGlobal('localStorage', mock)`, its `getItem`,
  `setItem` and `removeItem` each a `vi.fn()`.
- Call `vi.restoreAllMocks()` before creating new mocks.
- Reset module state with `vi.mock()` factories, or `vi.resetModules()`
  and a dynamic `import()`.
- Assert that a wrapper, as a modal, renders its content inside itself.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 4e3f185dea6a -->
