# Python Standards

The Python app is held by Ruff and pytest at full strength.

## The Rule

- A source is a `.py` file under `src/` when it exists, else anywhere in
  the app, the tree coverage measures; `is_source` in
  `bin/_python/lib/sources.sh`, which `bin/test` and `bin/changed` share,
  leaves out only `tests/`, `.venv/` and a root `conftest.py`.
- Every source `<dir>/<name>.py` (or `src/<dir>/<name>.py`) but a package's
  `__init__.py` has its twin `tests/<dir>/test_<name>.py`, or
  `tests/<dir>/<name>_test.py` when only that exists. `bin/changed` fails a
  changed source with no twin, `bin/ci` any. `bin/test` runs a named source's
  twin and a named folder's sources and tests, and fails a named source with no
  twin, a named file or folder with no source or test, a test of either name
  under `tests/` with no source, and a non-source so named outside `tests/`.
- Every source is at 100% coverage. `bin/ci` checks every source;
  `bin/changed` checks the changed ones, and a changed test holds its source
  to the same bar. pytest runs with `addopts` and `PYTEST_ADDOPTS` cleared and
  `-W error`, so a warning fails the test that raises it, and `bin/test`
  fails a run with no coverage report (`full-coverage.md`).
- Ruff formats every file and lints it with its default rules and any the config
  adds through `extend-select`; `bin/lint` fails a finding, and `tests/guards`
  fails a Ruff setting but `target-version`, `line-length`, `indent-width`,
  `src`, `format` or lint `extend-select` (`no-lint-exceptions.md`).
- `bin/build` compiles every `.py` file and Python-shebang script git lists,
  tracked or untracked and not ignored, outside `.venv/`, `node_modules/`,
  `.flow-states/` and, in a root app, a top-level folder `is_app_dir` takes
  for its own app, then type-checks those and every `.pyi` with
  `mypy --strict`, a `.pyi` beside its `.py` in a second run, failing on a
  compile or mypy error or when the app lacks mypy.
- `.python-version` pins Python; outside CI, `bin/ci` and `bin/dependencies`
  fail unless uv finds an installed Python that matches it. Every Python script
  runs uv with `UV_PYTHON_DOWNLOADS=never`; bin-stubs' twin tests fail when
  `bin/dependencies` or the shared `toolchain.sh` lets uv download a Python.
- `packages_check` fails, as `packages.md` states, when
  `uv sync --locked --offline --check` fails: `uv.lock` does not
  match `pyproject.toml` or `.venv` does not match `uv.lock`.
- Trigger: any change to a Python `bin/` script.
<!-- audited: 94588dde43ed -->
