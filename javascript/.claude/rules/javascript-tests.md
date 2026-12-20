---
paths:
  - "**/*.{js,mjs,cjs,jsx}"
---
# JavaScript Tests

Each JavaScript source has a twin test.

## The Rule

- Each source (`.js`, `.mjs`, `.cjs`, `.jsx`) has one twin test:
  `tests/<path>.test.<ext>` or `tests/<path>.spec.<ext>`, or beside it as
  `<name>.test.<ext>`, `<name>.spec.<ext>` or `test-<name>.<ext>`;
  `bin/test` fails the rest.
- A limit goes in the test's own call or callback.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: a0ca4942227d -->
