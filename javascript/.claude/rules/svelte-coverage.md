---
paths:
  - "**/*.svelte"
---
# Svelte Coverage

Write markup whose every branch a test can reach.

## The Rule

- For an `{#each}` in a `<select>`, use `{@html}` option strings or
  `$effect` with `bind:this`.
- For an `{#if}` on an inline reactive expression, read the value from
  `$state` set at load.
<!-- audited: a7db9f4ed25b -->
