# Tree Hash

A `bin/ci` skip stands only on a hash of every file an app's steps read.

## The Rule

- Extend `outside_list` when a tool starts reading a file outside the app,
  or one `leave_out` drops.
- When a tool cannot answer and what it read may lead out of the app, make
  a hash that never repeats.
- The twin tests fail a hash that misses such a file or changes with
  nothing changed.
<!-- audited: 06169964795d -->
