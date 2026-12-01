# Language Parity

Every language ships the same gate and contract, so repos behave alike.

## The Rule

- Each language ships `ci`, `changed`, `format`, `lint`, `build`, `test`
  and `dependencies` in `bin/_<language>/`, plus `open` and `qa` when its
  apps serve, and `<language>-standards.md` saying what its gate demands
  of the code; `test/run` fails a missing or non-executable script.
- Each `bin/ci` runs and reports its four steps at once, writes its sentinel
  on a full pass, skips a step whose sentinel holds the tree hash unless
  `--force`, and `--clean` clears it; twins fail the rest.
- Each `bin/changed` lists changed files once for the others; one given no
  paths and no `--all` reads `bin/changed --files`; twins fail the rest.
- A behavior added to one language lands in every language it applies to,
  in the same change, with its case in each script's twin.
<!-- audited: ae854c7c3caa -->
