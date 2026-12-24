# No Lint Exceptions

A finding is fixed in the code it flags, never silenced.

## The Rule

- Put a rule no code can satisfy to the user.
- `BANNED_SUPPRESSIONS` in `tests/guards` fails a suppression comment,
  attribute or directive outside a `linguist-generated` file.
- A lint or format config only raises rules, turns off one only a comment
  can satisfy, or sets the keys its tool's `*_KEYS` list allows;
  markdownlint takes no config. `tests/guards` fails the rest.
<!-- audited: 2fe99deaf11a -->
