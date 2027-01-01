---
paths:
  - "**/{app,bin,src,lib,test,tests}/**"
---
# Code Patterns

Decide on purpose what a missing or default value does.

## The Rule

- Fail loudly when a required value is missing.
- Store null for an absent optional, and fix a schema that refuses it.
- Pick a default record by a meaningful attribute.
<!-- audited: 7da490024818 -->
