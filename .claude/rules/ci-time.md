# CI Time

An app's full `bin/ci` stays within its `.ci-timeout`; `bin/_ci-timeout`
fails a slower run.

## The Rule

- Make a slow app faster; leave `.ci-timeout` to `bin/ci`.
- When `bin/commit` times out, run `bin/ci`, then commit again.
<!-- audited: ea24d5bd640d -->
