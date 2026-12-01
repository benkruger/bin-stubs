# Packages

Only `bin/dependencies` installs or updates an app's packages; every other
gate script runs `packages_check`.

## The Rule

- `tests/guards` fails an `INSTALL_COMMANDS` line in any other gate script
  or helper, a `uv run` that syncs, and a `bin/dependencies` that installs
  without updating.
<!-- audited: 2fbf980fecd3 -->
