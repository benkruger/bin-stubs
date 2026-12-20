---
paths:
  - "**/*.{py,pyi,ipynb,rb,rake,gemspec}"
  - "**/{Gemfile,Rakefile,pyproject.toml,setup.cfg,tox.ini}"
  - "**/{pytest.ini,.pytest.ini,pytest.toml,.pytest.toml}"
---

# Warnings Raise

No code or test setting turns a warning off.

## The Rule

- In Python, never filter, catch or reset warnings, by the `warnings`
  module, a pytest mark or pytest's `filterwarnings` key;
  `python_silencers` fails them.
- In Ruby, set `$VERBOSE`, `$-v`, `$-w` and each `Warning[…]` entry only to
  `true`, never redefine `Warning` or call `silence_warnings`;
  `ruby_silencers` fails them.
<!-- audited: 8cd7f2d36d52 -->
