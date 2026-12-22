---
paths:
  - "**/*.svelte"
---
# Svelte Components

Write Svelte 5 components by these patterns.

## The Rule

- Check `result.ok` before a success message or navigation.
- Pass child-to-parent messages as callback props (`onNavigate`).
- Use `$state` and `$derived` for local reactivity, `svelte/store` across
  components.
- Read each tracked variable synchronously in the `$effect` body.
- Sort on the raw value (ISO or numeric), with sort keys precomputed at
  load.
- Call `preventDefault()` first in a form submit handler.
- Send a conditional field only when its render condition holds and it
  is non-blank, and reset dependent `$state` when the controlling
  selection changes.
<!-- audited: 7275c645cdf3 -->
