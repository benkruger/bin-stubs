# Script Standards

Every bash script is strict, formatted and shellcheck-clean, because the
gate runs it unattended; `tests/guards` fails the rest.

## The Rule

- An entry point is executable and its first command is
  `set -euo pipefail`; a sourced helper (`lib/*.sh`, `_run_quiet`) is not
  an entry point.
- `shellcheck -x -P SCRIPTDIR` reports nothing.
- `bin/format` writes every script as `shfmt -i 2 -ci` does.
<!-- audited: 313639372fce -->
