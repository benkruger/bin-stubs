---
paths:
  - "**/*.svelte"
---
# Svelte Coverage

Write markup whose every branch a test can reach.

## The Rule

- In an `{#each}` of `<option>`, write the value as a string,
  ``value={`${id}`}``, and rerender with the same ids in the test.
- For an `{#if}` on an inline reactive expression, read the value from
  `$state` set at load.
<!-- audited: 8b165aa3d247 -->
