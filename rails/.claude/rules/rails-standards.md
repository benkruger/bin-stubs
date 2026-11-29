# Rails Standards

The Rails app is held by RuboCop, Brakeman, Zeitwerk and Minitest in full.

## The Rule

- `bin/_rails/lib/sources.sh` maps each source `app/<path>.rb` to its twin
  `test/<path>_test.rb` and `lib/<path>.rb` to `test/lib/<path>_test.rb`.
  `bin/changed` fails a changed source with no twin. `bin/test` runs a named
  source's twin and a named folder's sources and tests. It fails a named file
  neither a source nor a `test/*_test.rb` file, a named folder holding no source
  or test, a source it checks with no twin, a test it checks whose source does
  not exist, bar one in `test/` `integration`, `system`, `support`, `dummy` or
  `fixtures`, and a non-source `_test.rb` file it checks outside `test/`,
  `vendor/`, `tmp/`, `log/`, `coverage/`, `.flow-states/` and nested apps, whose
  Ripper parse has a `MINITEST_BASES` superclass or `Class.new` argument, or
  requires or loads a path ending `test_helper` or `minitest_helper`, or
  `minitest` or `minitest/*`.
- `rails test` runs after `db:test:prepare` given `config/database.yml`, failing
  on a warning raised from a file under the app's root outside `vendor/`.
  `test/test_helper.rb` starts SimpleCov with 100% line and branch coverage
  before the app loads. `bin/test` fails any source it checks below 100% lines
  or branches in SimpleCov's resultset, or with no row: with `--all`, as
  `bin/ci` runs it, every `app/` and `lib/` `.rb` file; given paths, the sources
  of the tests they name; given neither, the changed sources and tests' sources.
  SimpleCov's own minimum, over every loaded file, fails it only under `--all`.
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
  or `test/fixtures`; one there runs only as a changed source's twin.
- Trigger: any change to a Rails `bin/` script or `test/test_helper.rb`.
<!-- audited: 1dcfe956e8dc -->
