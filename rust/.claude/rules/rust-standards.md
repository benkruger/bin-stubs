# Rust Standards

The Rust package is held by rustfmt, Clippy and cargo test under full line
coverage.

## The Rule

- `bin/format` rewrites the package with `cargo fmt`, and with `--check`
  runs `cargo fmt --check`, which fails on unformatted code.
- `bin/lint` runs Clippy on every target of every workspace member and
  fails on any warning; `bin/build` builds every member.
- `bin/build`, after `packages_check`, fails a tracked or new `.rs` file outside
  `target/` that `orphan_sources` finds no crate root reaching: a root is a
  package's `src/lib.rs`, `src/main.rs`, `build.rs`, a file directly in
  `src/bin`, `tests`, `examples` or `benches`, or a `main.rs` one folder
  below one of them, or a target's `path` or `[package]` `build`; a file
  reaches another through `mod`, `#[path]` and `include!`. Trigger: an edit
  to `orphan_sources` or to what counts as a root.
- Every Clippy lint runs at its default level or higher
  (`no-lint-exceptions.md`); the code changes until Clippy passes.
- `bin/test` runs every member's suite under `cargo llvm-cov` and fails on
  a failing test or below 100% line coverage of the workspace; with no
  rustup, it takes LLVM's tools from `llvm-cov` on `PATH` or Homebrew's
  `llvm`.
- `bin/changed` runs `bin/format`, `bin/lint` and `bin/test` over the
  whole workspace when any file in the app changed since the last commit.
- `bin/dependencies` runs `cargo update`, then `cargo fetch`, as
  `packages.md` states; `packages_check` fails when
  `cargo fetch --offline --locked` fails: a crate is missing or
  `Cargo.lock` does not match `Cargo.toml`.
- `bin/build`, `bin/lint` and `bin/test` run cargo offline, with
  `CARGO_NET_OFFLINE=true`, so only `bin/dependencies` reaches the network;
  `tests/run` fails one that runs cargo without it.
- `rust-toolchain.toml` pins the toolchain. Outside CI, `bin/ci` fails when
  the file is missing or names no channel and, for a numbered channel,
  unless that rustc is active. Every Rust script, `bin/dependencies`
  included, runs with `RUSTUP_AUTO_INSTALL=0`, so rustup never installs the
  pinned toolchain; `tests/run` fails when `bin/dependencies` or the
  scripts' shared toolchain setup leaves it unset.
- Trigger: any change to a Rust `bin/` script.
<!-- audited: 33e846d9c896 -->
