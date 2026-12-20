# No Lint Exceptions

A finding is fixed in the code it flags, never silenced.

## The Rule

- `BANNED_SUPPRESSIONS` in `tests/guards` fails a suppression comment,
  attribute or directive.
- A lint or format config only raises rules, turns off one only a comment
  can satisfy, or sets the keys its tool's `*_KEYS` list allows;
  markdownlint takes no config. `tests/guards` fails the rest.
<!-- audited: acc46c4755dc -->
