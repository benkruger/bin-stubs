# Language Parity

Every language ships the same gate and contract.

## The Rule

- Each language ships `ci`, `format`, `lint`, `build`, `test` and
  `dependencies`, plus `open` and `qa` when its apps serve, and a
  `<language>-standards.md` updated with what its gate demands;
  `checks/test/shared` fails a missing or non-executable script.
- Each `bin/ci` ends in `run_ci` from `bin/lib/gate.sh`.
- Copy an edit to a file in `*/bin/lib/` over every other of its name there,
  all but `toolchain.sh`, `sources.sh` and `ranges.pl`; `copies_findings` in
  `checks/test/shared` fails a missed copy.
- A behavior added to one language lands in every language it applies to,
  in the same change; the twins fail a language that breaks this contract.
<!-- audited: 47bdc53fc1ba -->
