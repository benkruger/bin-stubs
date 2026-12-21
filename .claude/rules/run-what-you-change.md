# Run What You Change

A green `bin/ci` is not proof: run what changed and watch what it does
before reporting done.

## The Rule

- A `bin/` script: run it, in its cheapest real form.
- A flow the browser touches: run `bin/qa`.
- A probe or check: prove it can fail, telling healthy from broken.
- Read `bin/ci` by its PASS, FAIL and SKIP lines, never by its last lines.
<!-- audited: 414e0f4622da -->
