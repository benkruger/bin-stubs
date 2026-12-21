---
paths:
  - "**/*.svelte"
---
# Svelte Components

Write Svelte 5 components by these patterns.

## The Rule

- Check `result.ok` before a success message or navigation, and handle
  errors as sibling components do.
- Pass child-to-parent messages as callback props (`onNavigate`), not
  custom events.
- Use `$state` and `$derived` for local reactivity, `svelte/store` across
  components.
- Read each tracked variable synchronously in the `$effect` body.
- Sort on the raw value (ISO or numeric), not a formatted string, with
  sort keys precomputed at load.
- A form submit handler takes the event and calls `preventDefault()` first.
- Send a conditional field only when its render condition holds and it
  is non-blank, and reset dependent `$state` when the controlling
  selection changes.
<!-- audited: 9f1d42448ec8 -->
