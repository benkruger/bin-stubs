---
paths:
  - "**/*.{rb,rake,gemspec}"
  - "**/{Gemfile,Rakefile}"
---
# Rails Warnings

No Ruby code or test setting turns a warning off.

## The Rule

- Set `$VERBOSE`, `$-v`, `$-w` and each `Warning[…]` entry only to `true`;
  `ruby_silencers` fails the rest.
<!-- audited: 36e4294a5a27 -->
