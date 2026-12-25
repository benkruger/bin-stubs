---
paths:
  - "**/*.{js,mjs,cjs,jsx}"
---
# JavaScript Tests

Each JavaScript source has a twin test.

## The Rule

- Each source (`.js`, `.mjs`, `.cjs`, `.jsx`, bar what `is_node_setting`
  names, as `eslint.config.js`) has one twin test:
  `tests/<path>.test.<ext>` or `tests/<path>.spec.<ext>`, or beside it as
  `<name>.test.<ext>`, `<name>.spec.<ext>` or `test-<name>.<ext>`;
  `bin/test` fails the rest.
- A link to a source of the same app gets no twin; `bin/test` fails a link
  to any other script.
- A limit goes in the test's own call or callback.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 8965991369cf -->
