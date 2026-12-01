# Rule Authoring

A rule holds only what the agent needs, said once and briefly.

## The Rule

- Say what the agent does, in positive form, and name the check that
  enforces it; how a check works lives in its code and failure message.
- A rule covers one topic; one constraint has one owner; other rules cite
  its file by name and state only what it says.
- A rule lives in the `.claude/rules/` folder of the tree it governs; one
  binding only some files opens with their globs in `paths:`.
- One H1 and a one-line principle; every H2 is `## The Rule` or a scope.
  Imperative, present tense; commands only as the hooks allow (`bin/*`).
- `tests/guards` fails a rule over 20 lines, 2,000 characters or 80 a line,
  rules loaded at launch over 12,000 characters in all, other
  frontmatter, a bad H1, a `NARRATIVE_HEADING`, `BACKWARD_FACING` wording,
  a missing cited rule and an unmatched stamp.
- Edit a rule only through `bin/commit`, whose review refuses a rule this
  file fails and stamps one it passes; a fix only cuts.
<!-- audited: 8cba68e104d8 -->
