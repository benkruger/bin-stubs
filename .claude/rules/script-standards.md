---
paths:
  - "**/*.{sh,bash}"
  - "**/{bin,test,tests,checks,.githooks}/**"
  - "**/.claude/hooks/**"
---
# Script Standards

Every bash script is strict, formatted and shellcheck-clean; `tests/guards`
fails the rest.

## The Rule

- An entry point is executable and its first command is
  `set -euo pipefail`; a sourced helper (`lib/*.sh`, `_run_quiet`) is not
  an entry point.
- `bin/lint` reports nothing and `bin/format --check` rewrites nothing.
<!-- audited: bfef542f495f -->
