# Language Parity

Every language ships the same gate and contract.

## The Rule

- Each language ships `ci`, `format`, `lint`, `build`, `test` and
  `dependencies`, plus `open` and `qa` when its apps serve, and a
  `<language>-standards.md` updated with what its gate demands;
  `test/run` fails a missing or non-executable script.
- Each `bin/ci` ends in `run_ci` from `bin/lib/gate.sh`.
- Step programs `changed_readers` in `test/lib/seeds.sh` lists read
  `changed_files` when given no paths and no `--all`.
- A behavior added to one language lands in every language it applies to,
  in the same change; the twins fail a language that breaks this contract.
<!-- audited: cf97d3708751 -->
