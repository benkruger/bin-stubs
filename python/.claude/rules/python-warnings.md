---
paths:
  - "**/*.{py,pyi,ipynb}"
  - "**/{pyproject.toml,setup.cfg,tox.ini}"
  - "**/{pytest.ini,.pytest.ini,pytest.toml,.pytest.toml}"
---
# Python Warnings

No Python code or test setting turns a warning off.

## The Rule

- Leave every warning raised; `python_silencers` in `tests/guards` fails a
  `warnings` filter, catch or reset, a pytest mark or `filterwarnings`.
<!-- audited: dcd5767ba59f -->
