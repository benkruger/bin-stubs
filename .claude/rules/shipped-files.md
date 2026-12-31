---
paths:
  - "**/bin/**"
  - ".claude/**"
---
# Shipped Files

Change a file `checks/copy-list` names only in bin-stubs; `checks/bin/guards`
fails a changed copy.

## The Rule

- When a shipped file needs a fix, tell the user the file and the fault.
<!-- audited: 74e79c48e600 -->
