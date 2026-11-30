# Tree Hash

A `bin/ci` skip stands only on a hash of the files the app's steps read.

## The Rule

- `tree_hash` hashes the app's own files, its configs and tool versions,
  and each file outside the app `outside_list` finds: the target of each
  symlink in the app that git does not ignore, and for Rust, the local
  packages and targets `cargo metadata` names, the workspace manifest and
  its `Cargo.lock`, and each file a `#[path]` or `include*!` names, with
  its module folder; for Python, the app's `uv.lock` or the nearest one
  above it, and the `pyproject.toml` beside that `uv.lock`, and the local
  packages in the lock the app depends on; for Rails, the path gems Bundler
  reads in `Gemfile.lock`; for TypeScript, each file `tsc --listFilesOnly`
  lists; for TypeScript and JavaScript, the nearest `package-lock.json` and
  each folder it holds or links; for iOS, the path packages and the workspace
  and project references; for shell, each script sourced by a fixed or
  script-relative path. A file outside the app none of these names, such
  as one a JavaScript, Python or Ruby import reaches by a relative path,
  is not hashed. When a tool cannot answer, the hash takes a value that
  never repeats, so `bin/ci` never skips on it. The twin tests fail a
  language whose hash misses a change to such a file, and a Rust, Python,
  Rails, TypeScript or JavaScript one whose hash changes with nothing
  changed. Trigger: any change to `tree_hash`, `outside_list` or a helper
  they call.
<!-- audited: ec2cdc79475b -->
