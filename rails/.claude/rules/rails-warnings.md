---
paths:
  - "**/*.{rb,rake,gemspec}"
  - "**/{Gemfile,Rakefile}"
---
# Rails Warnings

No Ruby code or test setting turns a warning off.

## The Rule

- Set `$VERBOSE`, `$-v`, `$-w` and each `Warning[…]` entry only to `true`,
  with no `silence_warnings` block; `checks/bin/guards` fails the rest.
<!-- audited: 5ef124857a9e -->
