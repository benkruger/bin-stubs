# Python Standards

A Python app passes Ruff, `mypy --strict` and pytest at 100% coverage, and
a warning fails the test that raises it.

## The Rule

- Each source `<dir>/<name>.py` (under `src/` when it exists), bar a
  package's `__init__.py`, has its twin `tests/<dir>/test_<name>.py`.
- mypy checks every `.py`, `.pyi` and Python-shebang script.
- `.python-version` pins Python, and uv never downloads one: install it.
<!-- audited: 53b2acb57dc2 -->
