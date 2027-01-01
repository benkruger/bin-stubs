---
paths:
  - "**/*.{sh,bash}"
  - "**/{bin,test}/**"
---
# Shell Patterns

Check each command's status in a function an `if`, `||` or `&&` calls, where
`set -e` is off.

## The Rule

- Set the `trap … EXIT` that cleans up before making what it cleans.
- Print the result to stdout and messages to stderr.
<!-- audited: b703d601f3a4 -->
