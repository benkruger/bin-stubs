# Script Standards

Every script starts with `#!/usr/bin/env bash`; `checks/test/shared` fails
any other shebang.

## The Rule

- Delete a script nothing calls.
- Give each script in `local/commands/` and `local/lib/`, and
  `local/install`, its twin in `local/test/`; `local/bin/test` fails one
  with none.
- Give each script in a language's or `local`'s `bin/` its twin at the same
  path in that app's tests folder, and each in the root `bin/`, `checks/`,
  `.claude/hooks/` and `.claude/skills/` its twin in `checks/test/`;
  `local/test/harness/run` fails one with none.
- Keep checks no one script owns in `checks/test/shared`.
- Take the user's go on a plan as the yes `new-bin-scripts.md` waits for.
<!-- audited: 1df3b12af561 -->
