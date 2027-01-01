# Work Loop

Every change takes one path: a branch folder, a commit per fix, one squash.

## The Rule

- Start with `start <branch>`, given a 10-minute limit, then edit and run
  every script in `.worktrees/<branch>`, by its relative path.
- Fix a failing `bin/ci` first, in its own commit.
- Test a behavior with one normal case that passes and one that fails; add
  another only for a case a normal repo hit or one that loses work.
- Run `bin/ci --test <file>` or `bin/ci --changed`; leave full `bin/ci`
  to `commit`.
- Report once at the end, naming each commit and what it fixed.
<!-- audited: 91396ff7042e -->
