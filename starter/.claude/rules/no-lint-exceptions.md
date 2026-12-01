# No Lint Exceptions

A finding is fixed in the code it flags, never silenced, and every linter
rule stays on.

## The Rule

- Never write a suppression comment, attribute or directive;
  `BANNED_SUPPRESSIONS` and `rust_quiet_attrs` in `tests/guards` fail them.
- Never loosen a lint or format config: a config only raises rules or sets
  the keys its tool's `*_KEYS` list allows; Clippy, Brakeman and markdownlint
  take no config, Prettier no ignore file, and mypy reads only
  `[tool.mypy]`. `tests/guards` fails the rest.
<!-- audited: 31ccc2844bf2 -->
