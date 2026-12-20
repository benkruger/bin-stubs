---
paths:
  - "**/bin/**"
  - "**/{package.json,package-lock.json,Gemfile,Gemfile.lock}"
  - "**/{pyproject.toml,uv.lock,Cargo.toml,Cargo.lock,Package.swift}"
---
# Packages

Only `bin/dependencies` installs or updates an app's packages; every other
gate script runs `packages_check`.

## The Rule

- `tests/guards` fails an `INSTALL_COMMANDS` line in any other gate script
  or helper and a `bin/dependencies` that installs without updating.
<!-- audited: f2d2a09e4c8d -->
