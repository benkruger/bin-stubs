---
paths:
  - "**/*.{py,ipynb}"
  - "**/{pyproject.toml,setup.cfg,tox.ini}"
  - "**/{pytest.ini,.pytest.ini}"
---
# Python Warnings

No Python code or test setting turns a warning off; `checks/bin/guards`
fails one that does.
<!-- audited: a1aa6060873b -->
