---
paths:
  - "**/*.{py,pyi}"
  - "**/{pyproject.toml,setup.cfg,uv.lock,.python-version}"
---
# Python Standards

A Python app passes Ruff, `mypy --strict` and pytest at 100% coverage, and
a warning fails the test that raises it.

## The Rule

- mypy checks every `.py`, `.pyi` and Python-shebang script, and reads only
  `[tool.mypy]`; `tests/guards` fails the rest.
- `.python-version` pins Python, and uv never downloads one: install it.
- `uv run` never syncs; `tests/guards` fails one that does.
- Keep `uv audit` clean; `bin/ci` runs it.
<!-- audited: ab8992f11eee -->
