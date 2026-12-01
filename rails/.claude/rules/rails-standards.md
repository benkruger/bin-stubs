# Rails Standards

A Rails app passes RuboCop, Brakeman, a Zeitwerk eager load and Minitest
at 100% line and branch coverage, with no Ruby warning.

## The Rule

- Each source `app/<path>.rb` has its twin `test/<path>_test.rb`, and
  `lib/<path>.rb` has `test/lib/<path>_test.rb`; a test under
  `test/integration`, `system`, `support`, `dummy` or `fixtures` needs no
  source.
- `test/test_helper.rb` starts SimpleCov before the app loads.
- `bundler-audit` finds nothing; system tests run only under `bin/qa`.
- `.ruby-version` pins Ruby.
<!-- audited: 8794508f5b75 -->
