# JavaScript Standards

Biome and the app's own tests under c8 hold the JavaScript app at full strength.

## The Rule

- A source is a `.js`, `.mjs`, `.cjs` or `.jsx` file below a folder that
  `is_source` keeps; `e2e/` holds `bin/qa`'s specs, neither source nor test.
- Every source has a twin test named `tests/<path>.test.<ext>`,
  `tests/<path>.spec.<ext>`, `<dir>/<name>.test.<ext>`,
  `<dir>/<name>.spec.<ext>` or `<dir>/test-<name>.<ext>`, where `<ext>` is `js`,
  `mjs`, `cjs` or `jsx`; `bin/changed` and `bin/test` share that one list, so a
  changed test holds its source too. `bin/changed` fails a changed source with
  no twin, `bin/ci` any, and `bin/test` a named one; `bin/test` runs the twins
  and tests it is given, a named folder's included, or finds, and fails a twin
  two sources share, a named file or folder holding no source or test, a test
  whose source does not exist and every `<name>_test` or `<name>-test` file.
- Every source is at 100% functions, lines, branches and statements under
  c8, all under `bin/ci`, changed ones under `bin/changed`.
- `bin/lint` skips `node_modules/` and `.flow-states/` at any depth, a top-level
  `dist/`, `tests/lib/*.pl` and the apps inside a root app; Biome lints every
  other `.js`, `.mjs`, `.cjs`, `.jsx`, `.json`, `.jsonc` and `.css` file with
  zero warnings on the rules `no-lint-exceptions.md` allows, and `bin/format`
  formats the same files; `bin/lint` leaves Markdown and bash to `tests/guards`
  and fails any other non-symlink file bar `UNGATED_NAMES` and `UNGATED_PATHS`.
- `bin/build` runs the package's `build` script, if any, and `node --check`
  on each `.js`, `.mjs` and `.cjs` file `bin/lint` keeps; either failing fails.
- `.nvmrc` pins Node; `packageManager` pins npm, installing from the lockfile.
  Every `bin/` script that runs Node disables its compile cache and, outside
  CI, activates Node via nvm and fails unless both pins are active.
- `npm audit` finds no moderate or worse advisory or `bin/ci` fails, even one
  whose sentinel holds the tree's hash; a vulnerable transitive package lifts
  through `package.json` `overrides`, a pin as `dependency-pins.md` states.
- `bin/dependencies` updates packages as `packages.md` states, then, when a
  `biome.json` or `biome.jsonc`, dotted or not, sits in the app or a folder
  above, rewrites it with `biome migrate --write` to match the installed Biome.
- A `bin/ci` step or `bin/qa` (outside `bin/ci`: Chromium, `playwright test`)
  fails even on exit 0 on `npm warn`, `DeprecationWarning` or a line opening
  `Warning:` and a space, any case; a failed test fails `bin/qa`.
- Trigger: any change to a JavaScript `bin/` script.
<!-- audited: 2a32a1f018fa -->
