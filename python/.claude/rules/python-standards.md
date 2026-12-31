---
paths:
  - "**/*.py"
  - "**/{pyproject.toml,setup.cfg,uv.lock,.python-version}"
---
# Python Standards

A Python app passes Ruff, `mypy --strict` and pytest at 100% coverage, and
a warning fails the test that raises it.

## The Rule

- `.python-version` pins Python, and uv never downloads one: install it.
- `uv run` never syncs; `checks/bin/guards` fails one that does.
- Keep `uv audit` clean; `bin/ci` runs it.
<!-- audited: 438d45b96f83 -->
