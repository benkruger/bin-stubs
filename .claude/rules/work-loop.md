# Work Loop

Each plan gets one branch folder, a commit per fix and one squash.

## The Rule

- Show only a plan that passes `review plan` on standard input.
- Run `start <branch>` with a 10-minute limit, then edit and run every
  script in `.worktrees/<branch>`, by its relative path.
- Fix a failing `bin/ci` first, in its own commit.
- Test a behavior with one normal case that passes and one that fails, plus
  any a normal repo hit or that loses work.
- Run `bin/ci --test <file>` or `--changed`; leave full `bin/ci` to `commit`.
- Report once at the end, with each commit and its fix.
<!-- audited: bd883ba32a15 -->
