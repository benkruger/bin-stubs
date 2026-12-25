---
paths:
  - "**/*.rs"
  - "**/{Cargo.toml,Cargo.lock,rust-toolchain.toml}"
---
# Rust Standards

A Rust workspace passes rustfmt, Clippy at its default levels or higher
with no warning, and `cargo test` at 100% line coverage.

## The Rule

- Every `.rs` file is a module rustfmt reaches, never only `include!`d;
  `bin/build` fails one rustfmt never formats.
- Clippy takes no config, and no attribute or `cfg!` allows or expects a
  lint; `rust_quiet_attrs` in `tests/guards` fails one.
- `rust-toolchain.toml` names its channel, and rustup never installs it:
  install it.
- Keep `cargo audit` clean; `bin/ci` runs it.
<!-- audited: ce8793da3edb -->
