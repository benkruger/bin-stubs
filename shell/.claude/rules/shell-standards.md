---
paths:
  - "**/*.{sh,bash}"
  - "**/{bin,test}/**"
---
# Shell Standards

A shell app, a folder no other language claims holding an executable
`test/run`, passes shfmt, shellcheck and a twin test for every script.

## The Rule

- Each script outside `test/`, bar one a root app's `.gitattributes` marks
  `linguist-vendored`, has its twin `test/<path>_test.sh`, less a `.sh`
  or `.bash` ending: `bin/ci` gets `test/bin/ci_test.sh`.
- `test/run` holds the checks no one script owns.
- Write each twin to run in parallel, sharing files only in `BIN_TEST_SHARED`.
- The one comment kept is a `# shellcheck source=` line.
<!-- audited: 6ff6208bfbc3 -->
