# Bin Scripts

Every tool runs through the `bin/` script that wraps it;
`.claude/hooks/require-bin` refuses a toolchain called directly.

## The Rule

- Fix a formatting finding with `bin/format`.
- Fix a toolchain mismatch from `bin/ci` by installing the pinned version.
- See a web app running with `bin/open [app folder]`.
- Search with `bin/scan`.
- Read the database only with `bin/query "<sql>"`.
- Keep your own temp files in the folder `bin/scratch` prints.
<!-- audited: a71c6ac6cd6b -->
