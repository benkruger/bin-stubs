---
paths:
  - "**/*.{sh,bash}"
  - "**/{bin,test,tests,checks}/**"
  - "**/.claude/hooks/**"
---
# Script Standards

Every bash script is strict, formatted and shellcheck-clean;
`bin/ci checks` fails the rest.

## The Rule

- An entry point is executable and its first command is
  `set -euo pipefail`; a sourced helper (`lib/*.sh`, `_run_quiet`) is not
  an entry point.
<!-- audited: bb1f69bc5abd -->
