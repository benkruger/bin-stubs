---
paths:
  - "**/{package.json,package-lock.json,Gemfile,Gemfile.lock}"
  - "**/{pyproject.toml,uv.lock,Cargo.toml,Cargo.lock,Package.swift}"
---
# New Dependencies

Adding a dependency is the user's decision.

## The Rule

- When a task seems to need a new package, stop and name the package,
  the gap it fills and the alternatives; prefer what the lockfile holds.
- Add a package only when the user or the filed plan names it: that one
  alone, in the manifest, then run `bin/dependencies`; never edit a
  lockfile by hand.
<!-- audited: 566993aae680 -->
