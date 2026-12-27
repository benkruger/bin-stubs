# Tree Hash

A `bin/ci` skip stands only on what git says changed.

## The Rule

- When an app uses a file outside its folder, list it in `.ci-inputs`.
- The twin tests fail a hash that misses such a file or changes with
  nothing changed.
<!-- audited: 45176b51cbb3 -->
