---
paths:
  - "**/checks/**"
  - "**/{package.json,package-lock.json,Gemfile,Gemfile.lock}"
  - "**/{pyproject.toml,uv.lock,Cargo.toml,Cargo.lock,Package.swift}"
---
# Dependency Pins

A dependency held back, overridden, patched or installed from outside its
registry is a pin, kept only as long as its reason.

## The Rule

- When an update breaks the gate, fix the code; pin only when no change to
  it, however large, can make the update work.
- Land every pin with an executable check in `checks/` that names the pin
  on its `pins=<name>` line, says what blocks it and fails from its
  `revisit=YYYY-MM-DD` date, at most 30 days out; `checks/bin/guards`
  fails a held package no such line names.
- On the revisit date, try the update again; drop the pin if it works,
  or set a new date.
<!-- audited: e034436b53c6 -->
