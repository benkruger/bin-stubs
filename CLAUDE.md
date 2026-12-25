# bin-stubs

## Running Things

- `bin/ci` is this repo's gate. It runs the twin tests under `test/` and
  `tests/run`, which need node, uv, ruby with bundler, cargo,
  cargo-llvm-cov with LLVM's tools, cargo-audit, Xcode, shellcheck,
  shfmt, markdownlint-cli2, ripgrep, jq and Perl's PPI installed.
