---
paths:
  - "**/bin/**"
---
# Gate Scripts

The root `bin/` holds the one copy of each gate script, a language's under
`bin/_<language>/`, and runs every app; `tests/guards` fails a gate script
in any other `bin/` folder and any file under `bin/_root/`.
<!-- audited: 4251d5eae02f -->
