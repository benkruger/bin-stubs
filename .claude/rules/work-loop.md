# Work Loop

Every change takes one path: a branch folder, a commit per fix, one squash.

## The Rule

- Start with `bin/start <branch>`, then edit and run every script in
  `.worktrees/<branch>`, by its relative path.
- Fix a failing `bin/ci` first, in its own commit.
- Test a behavior with one normal case that passes and one that fails; add
  another only for a case a normal repo hit or one that loses work.
- Run `bin/test <file>` or `bin/ci --changed`; leave full `bin/ci`
  to `bin/commit`.
- Commit each fix alone with `bin/commit --no-push <branch> <msgfile>`,
  the message in a minted `/tmp/flow-commit-msg.*` file; edit nothing
  while it runs.
- Land with `bin/complete <branch> <msgfile>` from the branch folder, then
  return to the repo root.
- Report once at the end, naming each commit and what it fixed.
<!-- audited: 84884040db7f -->
