---
paths:
  - "**/*.{ts,tsx,mts,cts,json,jsonc,css}"
  - "**/{eslint,prettier}.config.*"
---
# TypeScript Standards

A TypeScript app passes Prettier, ESLint, strict `tsc` and Vitest at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- `tsconfig` stays `strict` with every check on and covers every file.
- Prettier, with no ignore file, and ESLint at error (`@eslint/js`,
  `typescript-eslint`, `@eslint/json`, `@eslint/css`) cover every file but
  Markdown, bash, the data `is_data` names and a `linguist-vendored`
  script in `public/` or `e2e/fixtures/`; `bin/lint` fails a file either
  misses; HTML, YAML, SCSS, Less and GraphQL need only Prettier.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
<!-- audited: 0b032d5140b1 -->
