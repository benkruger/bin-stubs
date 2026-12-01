# Script Standards

Every script here meets `starter/.claude/rules/script-standards.md`, because
it runs unattended in other people's repos.

## The Rule

- Every script starts with `#!/usr/bin/env bash`; `tests/run` fails any
  other shebang.
- Delete a script nothing calls.
<!-- audited: 50ad0499bba3 -->
