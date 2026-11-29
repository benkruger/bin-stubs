# Rails Standards

The Rails app is held by RuboCop, Brakeman, Zeitwerk and Minitest in full.

## The Rule

- Every source `app/<path>.rb` has its twin `test/<path>_test.rb`, and every
  `lib/<path>.rb` has its twin `test/lib/<path>_test.rb`, as the shared
  `bin/_rails/lib/sources.sh` maps them. `bin/changed` fails a changed source
  with no twin. `bin/test` runs a named source's twin and a named folder's
  sources and tests. It fails a named file neither a source nor a `test/`
  `_test.rb` file, a named folder holding no source or test, a source it
  checks with no twin, a test it checks outside `test/integration`,
  `test/system`, `test/support`, `test/dummy` and `test/fixtures` whose source
  does not exist, and a `_test.rb` file it checks outside `test/`, `vendor/`,
  `tmp/`, `log/`, `coverage/`, `.flow-states/` and nested apps; `rails test`
  runs with warnings on, failing on one raised from any file under the app's
  root outside `vendor/`, after `db:test:prepare` given `config/database.yml`.
- `test/test_helper.rb` starts SimpleCov with 100% line and branch coverage
  before the app loads. `bin/test` then reads SimpleCov's resultset and fails
  any source it checks below 100% lines or branches, or with no row: with
  `--all`, as `bin/ci` runs it, every `app/` and `lib/` `.rb` file; given paths,
  the sources of the tests they name, so a changed test holds its source; given
  neither, the changed sources and the changed tests' sources. Only with `--all`
  does SimpleCov's own minimum, over every file the run loads, fail `bin/test`.
- `bin/format` autocorrects with RuboCop under `--enable-pending-cops`; with
  `--check` it fails a Layout offense. `bin/lint` fails a Brakeman warning and
  a RuboCop offense, bar Layout under `--all`, left to `bin/format --check`,
  and leaves Markdown to `tests/guards`; cops follow `no-lint-exceptions.md`.
- `bin/build` eager-loads the app with Zeitwerk.
- `bin/dependencies` updates gems as `packages.md` states, then fails
  on any gem `bundler-audit` flags and on any Brakeman warning.
- `.ruby-version` pins Ruby; outside CI, `bin/ci` fails unless it is active.
- `bin/qa`, outside `bin/ci`, runs `rails test:system`; a failed test, or an
  output line matching `warn` or `deprecat` in any case, fails it, and
  SimpleCov's minimum does not. `bin/changed` hands `bin/test` a changed test
  `is_test` or `is_stray_test` admits, never under `test/system`, `test/dummy`
  or `test/fixtures`, which `rails test` given no path skips; one there runs
  only as a changed source's twin.
- Trigger: any change to a Rails `bin/` script or `test/test_helper.rb`.
<!-- audited: 31d794a34bc9 -->
