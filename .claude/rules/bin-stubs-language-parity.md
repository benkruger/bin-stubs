# Language Parity

Every language ships the same gate and contract.

## The Rule

- Each language ships `ci`, `format`, `lint`, `build`, `test` and
  `dependencies`, plus `open` and `qa` when its apps serve, and a
  `<language>-standards.md` updated with what its gate demands;
  `test/run` fails a missing or non-executable script.
- Each `bin/ci` ends in `run_ci` from `bin/lib/gate.sh`.
- `format` and `lint`, Rust's aside, read `changed_files` when given no paths
  and no `--all`.
- A behavior added to one language lands in every language it applies to,
  in the same change; the twins fail a language that breaks this contract.
<!-- audited: 45d4b8070eef -->
