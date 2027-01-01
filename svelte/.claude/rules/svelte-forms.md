---
paths:
  - "**/*.svelte"
---
# Svelte Forms

A form sends only what the user sees, and reports only what the server did.

## The Rule

- Call `preventDefault()` first in a submit handler.
- Check `result.ok` before a success message or navigation.
- Send a conditional field only when its render condition holds and it
  is non-blank.
- Reset dependent `$state` when the controlling selection changes.
<!-- audited: dc487e8c497b -->
