# CI Time

An app's full `bin/ci` stays within a fifth, or 5 seconds, of the time its
`.ci-timeout` holds for this machine and load; `bin/_ci-timeout` fails a
slower run.

## The Rule

- Make a slow app faster; only a passing `bin/ci` off `main` writes
  `.ci-timeout`.
- When `bin/commit` times out, run `bin/ci --force`, then commit again.
<!-- audited: 5626d968d938 -->
