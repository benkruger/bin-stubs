# Packages

Only `bin/dependencies` installs an app's packages; every other gate
script of a language with a manifest checks that they are there and
match it or its lockfile.

## The Rule

- `bin/dependencies` updates an app's packages to the newest versions its
  manifest allows, then installs them. `tests/guards` fails a
  `dependencies` script directly under a `bin/_<language>/` folder that
  has a line matching `INSTALL_COMMANDS` (npm, pnpm, yarn or bun
  `install`, `i`, `ci`, `add`, `update` or `upgrade`; uv `sync`, `add`,
  `lock` or `pip`; bundle `install`, `update`, `add` or `lock`; cargo
  `fetch`, `update`, `add` or `generate-lockfile`; `swift package update`
  or `resolve`; `xcodebuild -resolvePackageDependencies`; each with any
  options before its subcommand; `bundle` or `yarn` alone or with options
  only, as a command), and none matching `UPDATE_COMMANDS`, an `update`,
  `upgrade` or `--upgrade` argument. It fails a line matching
  `INSTALL_COMMANDS` in any other script directly under such a folder, and
  there a `uv run` line without `--no-sync` in a script that never holds
  `UV_NO_SYNC=1` or `UV_NO_SYNC=true`, unquoted. It fails a line matching
  `INSTALL_COMMANDS`, outside a quoted string, in a helper under that
  folder's `lib/`, bar a `uv sync` with `--check` or a `cargo fetch` with
  `--offline`. Trigger: any change to a gate script or helper.
- Every other gate script of a language whose
  `bin/_<language>/lib/toolchain.sh` defines `packages_check` runs it
  before any tool but `toolchain_check`, which a script runs first only
  when `CI` is unset, and it fails with "run bin/dependencies" when the
  packages are missing or do not match the manifest or lockfile;
  `bin/ci --clean` and `bin/changed --files` run no tool and skip it, and
  a `bin/ci` whose sentinel holds the tree's hash runs at most
  `toolchain_check` and the checks its `<language>-standards.md` runs on
  such a run, and skips it. `tests/guards` fails a `ci`,
  `changed`, `format`, `lint`, `build`, `test`, `open` or `qa` script
  directly under that `bin/_<language>/` folder that never names
  `packages_check`. Trigger: any change to how a gate script gets its
  packages.
<!-- audited: 891493d99940 -->
