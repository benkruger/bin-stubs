# Shell Standards

A shell app, a folder no other language claims holding an executable
`test/run`, is held by shfmt, shellcheck and a twin test for every source.

## The Rule

- A shell script is a `.sh` or `.bash` file, or one whose shebang runs `bash` or
  `sh`, bar a symlink and any file under `node_modules/` or `.flow-states/` at
  any depth. `bin/format` writes each one as `shfmt -i 2 -ci` does, and with
  `--check` fails on a file it would change and rewrites nothing; `bin/lint`
  fails on any `shellcheck -x -P SCRIPTDIR` finding, run with `SHELLCHECK_OPTS`
  unset. Trigger: a change to shell `bin/format` or `bin/lint`.
- `bin/build` fails a script with a shebang that is not executable, bar the
  sourced helpers `script-standards.md` names, a script `bash -n` cannot parse,
  run with `-O extglob` when a `shopt -s` in it names `extglob`, and an app with
  no executable `test/run`. Trigger: a change to shell `bin/build`.
- A source is a shell script outside `test/`, bar, in a root app, one the
  root `.gitattributes` marks `linguist-vendored`. Its twin is
  `test/<path>_test.sh`, less a `.sh` or `.bash` ending: `bin/ci` gets
  `test/bin/ci_test.sh`. Trigger: a change to `shell_sources` or
  `test_for_source`.
- `bin/test` runs the twin of each source named, each twin named and those of a
  named folder, and fails a source with no twin, a twin with no source, a folder
  holding neither and a file that is neither. It hands each other argument,
  `test/run` included, to every twin and to `test/run`. Given `test/run` and no
  other path, it runs only `test/run`; given a named path, it runs the named
  twins and, when `test/run` is also named, `test/run`; given no path, with or
  without `--all`, it first fails an app with no executable `test/run`, a
  source with no twin and a twin with no source, then runs every twin and
  `test/run`. It runs twins as many at once as the machine has CPUs, each with
  `BIN_TEST_SHARED` naming one folder every twin of the run shares, removed
  after the run. A twin it cannot run, one that exits non-zero or a failing
  `test/run` fails it; a passing run of twins prints `bin/test: N passed`.
  Trigger: a change to shell `bin/test`.
- `bin/changed` runs `bin/format` and `bin/lint` on the changed scripts,
  then fails a changed source with no twin and the deletions `deleted-files.md`
  names, and only when neither stands runs `bin/test` on the twins of the
  changed sources and the changed twins. `bin/dependencies` updates nothing and
  exits 0. Trigger: a change to shell `bin/changed` or `bin/dependencies`.
<!-- audited: 3d36e5634720 -->
