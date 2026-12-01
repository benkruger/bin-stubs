# JavaScript Standards

A JavaScript app passes Biome and its own tests under c8 at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- Each source (`.js`, `.mjs`, `.cjs`, `.jsx`) has one twin test:
  `tests/<path>.test.<ext>` or `tests/<path>.spec.<ext>`, or beside it as
  `<name>.test.<ext>`, `<name>.spec.<ext>` or `test-<name>.<ext>`.
- Biome formats and lints JS, JSON and CSS with zero warnings;
  `bin/lint` fails a file Biome misses, bar Markdown and bash.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
- End-to-end specs live in `e2e/` and run only under `bin/qa`.
<!-- audited: bd6b15c6b5fc -->
