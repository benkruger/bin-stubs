# TypeScript Standards

A TypeScript app passes Prettier, ESLint, strict `tsc` and Vitest at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- Each source `src/<path>.ts` (any `.ts`, `.tsx`, `.mts` or `.cts` outside
  `tests/`, `e2e/` and build output) has its twin
  `tests/<path>.test.<ext>`.
- `tsconfig` stays `strict` with every check on and covers every file.
- Prettier and ESLint at error (`@eslint/js`, `typescript-eslint`,
  `@eslint/json`, `@eslint/css`) cover every file but Markdown and bash;
  `bin/lint` fails a file either misses.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 4cc10de8484c -->
