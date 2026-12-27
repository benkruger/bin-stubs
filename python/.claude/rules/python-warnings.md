---
paths:
  - "**/*.{py,ipynb}"
  - "**/{pyproject.toml,setup.cfg,tox.ini}"
  - "**/{pytest.ini,.pytest.ini}"
---
# Python Warnings

No Python code or test setting turns a warning off; `tests/guards` fails
one that does.
<!-- audited: 183d5e46f248 -->
