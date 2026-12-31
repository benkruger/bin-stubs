# Script Standards

Every script starts with `#!/usr/bin/env bash`; `checks/test/shared` fails
any other shebang.

## The Rule

- Delete a script nothing calls.
- Give each script in `local/commands/` and `local/lib/`, and
  `local/install`, its twin in `local/test/`; `local/bin/test` fails one
  with none.
- Give any other script outside a `test/` folder, except `shell/add`, its
  twin in `checks/test/`, as `checks/test/bin/ci_test.sh` for `bin/ci`;
  `checks/test/run` fails one with none.
- Keep checks no one script owns in `checks/test/shared`.
- Take the user's go on a plan as the yes `new-bin-scripts.md` waits for.
<!-- audited: 8f8d4a384bed -->
