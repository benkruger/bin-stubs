# TypeScript Standards

Prettier, ESLint, `tsc` and Vitest hold the TypeScript app at full strength.

- A source is a `.ts`, `.tsx`, `.mts` or `.cts` file `is_source` accepts: in a
  subfolder, outside `tests/`, `e2e/`, `node_modules/`, `dist/`, `public/` and
  `coverage/`, not a `.test`, `.spec`, `.d.ts`, `.d.mts` or `.d.cts` file. Its
  twin is `tests/<path>.test.<ext>`, less a leading `src/`. `bin/changed` fails
  a changed source with no twin, `bin/ci` any, `bin/test` one named; `bin/test`
  runs its twin, reads a named folder as its sources and tests, and fails a twin
  two sources share, a named path holding no source or test, and a TypeScript
  `.test` or `.spec` file outside `e2e/` and `node_modules/`, twin to no source.
- Every source is at 100% functions, lines, branches and statements under
  Vitest's v8 coverage, all under `bin/ci`, changed ones under `bin/changed`
  with a changed test's source; `bin/test` fails a Vitest `setupFiles` source.
- `bin/format` and `bin/lint` skip `node_modules/`, `.venv/`, `.flow-states/` at
  any depth and apps in a root app; `bin/format` formats what Prettier parses
  bar Markdown and symlinks. `bin/lint` skips `tests/lib/*.pl`, leaves Markdown
  and bash to `tests/guards` and fails a file, bar symlinks, `UNGATED_NAMES`
  and `UNGATED_PATHS`, Prettier ignores or cannot parse, whose Prettier config
  sets `requirePragma` or `checkIgnorePragma`, or no ESLint rule covers.
- ESLint passes with zero warnings (`no-lint-exceptions.md`); `bin/lint` fails
  a file whose config sets a processor or another language, or leaves off a
  rule or the package of its recommended set: `@eslint/js` for a script,
  plus `typescript-eslint` for TypeScript, `@eslint/json` for JSON and
  `@eslint/css` for CSS, bar a core rule with its `@typescript-eslint/` twin on.
- `bin/build` runs the package's `build` script, if any, then `tsc --noEmit`,
  and fails when either fails or `tsc --showConfig` does not show `strict`
  true, no `STRICT_FLAGS` entry false, no `noCheck` and every TypeScript
  file in the app, or shows `skipLibCheck` over the app's own `.d.ts` file.
- `packageManager` pins npm, installing from `package-lock.json`. Every `bin/`
  script that runs Node turns off its `TMPDIR` compile cache and, outside CI,
  activates the `.nvmrc` Node via nvm and fails unless both pins are active.
- `npm audit` finds no moderate or worse advisory or `bin/ci` fails, even one
  whose sentinel holds the tree's hash; a vulnerable transitive package lifts
  through `package.json` `overrides`, a pin as `dependency-pins.md` states.
- A `bin/ci` step or `bin/qa` (outside `bin/ci`: Chromium, `playwright test`)
  fails even on exit 0 on `npm warn`, `DeprecationWarning` or a line opening
  `Warning:` and a space, any case; a failed test fails `bin/qa`.
- Trigger: any change to a TypeScript `bin/` script or `eslint.config.js`.
<!-- audited: 55ea46fca5ae -->
