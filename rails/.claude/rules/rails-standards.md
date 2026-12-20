---
paths:
  - "**/*.{rb,rake,gemspec,erb}"
  - "**/{Gemfile,Gemfile.lock,Rakefile,.ruby-version,.rubocop.yml}"
---
# Rails Standards

A Rails app passes RuboCop, Brakeman, a Zeitwerk eager load and Minitest
at 100% line and branch coverage, with no Ruby warning.

## The Rule

- Brakeman takes no config; `tests/guards` fails one.
- `bundler-audit` finds nothing.
- `.ruby-version` pins Ruby.
- The one comment kept is a magic comment Ruby reads.
<!-- audited: a6a2061003e2 -->
