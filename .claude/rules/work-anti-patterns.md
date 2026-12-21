# Work Anti-Patterns

Work by these patterns.

## The Rule

- Search the codebase, with variants, tests and configs, first.
- Read a line's history and tests before changing it.
- Audit with the security scanners and a security review, not opinions.
- Scope a shared resource by repo and branch.
- Restate the prohibited tools in a sub-agent's prompt.
- Cite in a plan only paths committed to the repo.
- Confirm a command is blocked, then hand it to the user as
  `! <command>`; never a temp file, heredoc, script or a block copied
  back.
- A denied permission rejects the goal, not the tool; ask what the
  objection was, and get the result no other way.
<!-- audited: 57f1f90558bf -->
