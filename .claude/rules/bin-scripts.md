# Bin Scripts

Every tool runs through the `bin/` script that wraps it;
`.claude/hooks/require-bin` refuses a toolchain called directly.

## The Rule

- Fix a formatting finding with `bin/ci --format --fix`.
- Fix a toolchain mismatch from `bin/ci` by installing the pinned version.
- See a web app running with `bin/open [app folder]`.
- Search with `scan`.
- Read the database only with `bin/query "<sql>"`.
- Keep your own temp files in the folder `scratch` prints.
<!-- audited: 9f69285fde8d -->
