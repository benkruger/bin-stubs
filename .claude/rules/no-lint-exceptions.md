# No Lint Exceptions

A finding is fixed in the code it flags, never silenced.

## The Rule

- Put a rule no code can satisfy to the user.
- `BANNED_SUPPRESSIONS` in `checks/bin/guards` fails a suppression comment,
  attribute or directive outside a file `authored-file-size.md` exempts.
- A lint or format config only raises rules, turns off one only a comment
  can satisfy, or sets the keys its tool's `*_KEYS` list allows;
  markdownlint takes no config. `checks/bin/guards` fails the rest.
<!-- audited: bddc575d3baa -->
