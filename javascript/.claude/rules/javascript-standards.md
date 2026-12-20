---
paths:
  - "**/*.{js,mjs,cjs,jsx,json,jsonc,css}"
---
# JavaScript Standards

A JavaScript app passes Biome and its own tests under c8 at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- Biome formats and lints JS, JSON and CSS with zero warnings;
  `bin/lint` fails a file Biome misses, bar Markdown and bash.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
<!-- audited: 69f5f39d7f80 -->
