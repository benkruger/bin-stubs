# Script Standards

Every script starts with `#!/usr/bin/env bash`; `test/run` fails any other
shebang.

## The Rule

- Delete a script nothing calls.
- Keep checks no one script owns in `test/run`, per `shell-standards.md`.
<!-- audited: a0083b1e4099 -->
