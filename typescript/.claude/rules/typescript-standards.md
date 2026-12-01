# TypeScript Standards

A TypeScript app passes Prettier, ESLint, strict `tsc` and Vitest at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- Each source `src/<path>.ts` (any `.ts`, `.tsx`, `.mts` or `.cts` outside
  `tests/`, `e2e/` and build output) has its twin
  `tests/<path>.test.<ext>`.
- `tsconfig` stays `strict` with every check on and covers every file;
  ESLint runs its recommended sets at error with zero warnings.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: 5fbe2cc3d1fd -->
