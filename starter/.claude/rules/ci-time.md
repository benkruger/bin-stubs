# CI Time

An app's full `bin/ci` stays within a fifth, or 5 seconds, of the time its
`.ci-timeout` holds for this machine and load; `bin/_ci-timeout` fails a
slower run.

## The Rule

- Make a slow app faster; only a passing `bin/ci` off `main` writes
  `.ci-timeout`.
<!-- audited: 232fbc5d9259 -->
