---
paths:
  - "**/*.{rb,erb}"
---
# Rails Private Data

Add a new PII field to `filter_parameters`, and serve unmasked PII with
`Cache-Control: no-store`.
<!-- audited: 80cf9f51050a -->
