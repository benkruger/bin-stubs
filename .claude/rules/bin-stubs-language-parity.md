# Language Parity

Every language ships the same gate and contract.

## The Rule

- Each language ships `ci`, `format`, `lint`, `build`, `test` and
  `dependencies`, plus `open` and `qa` when its apps serve pages, `migrate`
  when they use a database, a
  `<language>-standards.md` on what its gate demands and a
  `<language>-patterns.md` on what its linter lets through;
  `checks/test/shared` fails a missing one.
- Each `bin/ci` ends in `run_ci` from `bin/lib/gate.sh`.
- Give each language and `checks` these symlinks, the only exceptions to
  `self-contained-apps.md`: `app.sh` and `gate.sh` in `bin/lib/`, to those in
  `local/lib/`, and `harness` in the tests folder, to `local/test/harness/`.
  `ships_findings` in `checks/test/shared` fails a copy.
- A behavior added to one language lands in every language it applies to,
  in the same change; the twins fail a language that breaks this contract.
<!-- audited: 5059c8d09460 -->
