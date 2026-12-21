---
paths:
  - "**/*.svelte"
  - "**/vitest.config.*"
  - "**/*{.test,.spec}.*"
---
# Svelte Tests

Test Svelte components under Vitest and jsdom by these patterns.

## The Rule

- Stub storage with `vi.stubGlobal('localStorage', mock)`, its `getItem`,
  `setItem` and `removeItem` each a `vi.fn()`.
- Call `vi.restoreAllMocks()` before creating new mocks.
- Reset module state with `vi.mock()` factories, or `vi.resetModules()`
  and a dynamic `import()`.
- Include `node_modules/**` in a custom Vitest `exclude`.
- Assert that a wrapper component, as a modal, renders its content inside
  itself, not as a sibling.
<!-- audited: c9206dd44e77 -->
