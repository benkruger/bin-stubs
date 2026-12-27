---
paths:
  - "**/*.{rb,rake,gemspec}"
  - "**/{Gemfile,Rakefile}"
---
# Rails Warnings

No Ruby code or test setting turns a warning off.

## The Rule

- Set `$VERBOSE`, `$-v`, `$-w` and each `Warning[…]` entry only to `true`,
  with no `silence_warnings` block; `tests/guards` fails the rest.
<!-- audited: 3d4039f3931c -->
