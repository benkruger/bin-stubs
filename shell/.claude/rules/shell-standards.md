---
paths:
  - "**/*.{sh,bash}"
  - "**/{bin,test}/**"
---
# Shell Standards

Give each script outside `test/` its twin `test/<path>_test.sh`, less a `.sh`
or `.bash` ending: `bin/ci` gets `test/bin/ci_test.sh`.

## The Rule

- A script `.gitattributes` marks `linguist-vendored` needs no twin.
- `test/run` holds the checks no one script owns.
- Write each twin to run in parallel, sharing files only in `BIN_TEST_SHARED`.
- The one comment kept is a `# shellcheck source=` line.
<!-- audited: 6b19df16c300 -->
