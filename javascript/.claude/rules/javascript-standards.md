---
paths:
  - "**/*.{js,mjs,cjs,jsx,json,jsonc,css,html}"
---
# JavaScript Standards

A JavaScript app passes Biome and its own tests under c8 at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- Biome formats and lints JS, JSON, CSS, SCSS, YAML and GraphQL, and
  lints HTML; `bin/lint` fails a file Biome misses, bar Markdown, bash,
  Less, JSON5, the data `is_data` names and a `linguist-vendored` script
  in `public/` or `e2e/fixtures/`.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
<!-- audited: 84f415e49655 -->
