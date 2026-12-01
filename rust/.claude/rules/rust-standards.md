# Rust Standards

A Rust workspace passes rustfmt, Clippy at its default levels or higher
with no warning, and `cargo test` at 100% line coverage.

## The Rule

- Every `.rs` file is a module rustfmt reaches, never only `include!`d;
  `bin/build` fails one rustfmt never formats.
- `rust-toolchain.toml` names its channel, and rustup never installs it:
  install it.
<!-- audited: 258892c8b428 -->
