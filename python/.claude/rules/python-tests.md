---
paths:
  - "**/*.py"
  - "**/{pyproject.toml,pytest.ini,.pytest.ini}"
---
# Python Tests

Each Python source has a twin test.

## The Rule

- Each source `<dir>/<name>.py` (under `src/` when it exists), bar a
  package's `__init__.py`, has its twin `tests/<dir>/test_<name>.py`, or
  `tests/<dir>/<name>_test.py` when only that exists; `bin/test` fails
  the rest.
- A Django migration needs no twin and keeps Django's first line.
- A limit uses `pytest.mark.timeout(n)`.
- Patch a name where the code under test looks it up.
<!-- audited: 2a390c845a7c -->
