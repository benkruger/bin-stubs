# bin-stubs

## Running Things

- `bin/ci` is this repo's gate. It runs a tiny real app in each language's
  folder with the tests of that app's scripts, the tests of the commands in
  `local`, and the `checks` app: the guards and the tests under
  `checks/test/`.
- `local/bin/install` puts the commands in `~/.local/bin`; run it again after
  a change to `local/commands/` or `local/lib/` lands.
- They need node, uv, ruby with bundler, cargo, cargo-llvm-cov with LLVM's
  tools, cargo-audit, Xcode, shellcheck, shfmt, markdownlint-cli2, ripgrep,
  jq and Perl's PPI installed, and each app's packages from
  `bin/dependencies`.
