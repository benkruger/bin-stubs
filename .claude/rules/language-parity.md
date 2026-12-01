# Language Parity

Every language ships the same gate and contract, so repos behave alike.

## The Rule

- Each language ships `ci`, `changed`, `format`, `lint`, `build`, `test`
  and `dependencies` in `bin/_<language>/`, plus `open` and `qa` when its
  apps serve, and a `<language>-standards.md` updated with what its gate
  demands; `test/run` fails a missing or non-executable script.
- Each `bin/ci` runs and reports its four steps at once, writes its sentinel
  on a full pass, skips a step whose sentinel holds the tree hash unless
  `--force`, and `--clean` clears it; `bin/format --check` rewrites nothing,
  while `bin/format` and `bin/changed` rewrite unformatted code.
- Each `bin/changed` lists changed files once for the others; one given no
  paths and no `--all` reads `bin/changed --files`.
- A behavior added to one language lands in every language it applies to,
  in the same change, with its case in each script's twin; the twins fail
  a language that breaks this contract.
<!-- audited: 0d170959d7c6 -->
