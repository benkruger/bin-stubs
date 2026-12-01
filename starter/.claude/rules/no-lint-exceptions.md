# No Lint Exceptions

A finding is fixed in the code it flags, never silenced.

## The Rule

- Never write a suppression comment, attribute or directive;
  `BANNED_SUPPRESSIONS` and `rust_quiet_attrs` in `tests/guards` fail them.
- Never loosen a lint or format config: a config only raises rules, turns
  off one only a comment can satisfy, as RuboCop's `Style/Documentation`,
  or sets the keys its tool's `*_KEYS` list allows; Clippy, Brakeman and
  markdownlint take no config, Prettier no ignore file, and mypy reads
  only `[tool.mypy]`. `tests/guards` fails the rest.
<!-- audited: a2cf29bb98cc -->
