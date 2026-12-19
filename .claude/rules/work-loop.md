# Work Loop

Every change takes one path: a branch folder, a commit per fix, one squash.

## The Rule

- Start with `bin/start <branch>`, then edit and run every script in
  `.worktrees/<branch>`, by its relative path.
- Fix a failing `bin/ci` first, in its own commit.
- Give each fix a test that fails without it.
- Run `bin/test test/<path>_test.sh`; leave `bin/ci` to `bin/commit`.
- Commit each fix alone with `bin/commit --no-push <branch> <msgfile>`,
  the message in a minted `/tmp/flow-commit-msg.*` file; edit nothing
  while it runs.
- Land with `bin/complete <branch> <msgfile>` from the branch folder, then
  return to the repo root.
- Report once at the end, naming each commit and what it fixed.
<!-- audited: d8ad8a1fbd7b -->
