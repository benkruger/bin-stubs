# Test Collection

No runner setting, hook or config leaves a test or a test target out of
the run.

## The Rule

- `tests/guards` fails any key in `PYTEST_COLLECTION`, whatever its value,
  quoting or `=` or `:` separator, in pytest's section, as a table, dotted
  or inline-table key, its header's quotes and comment ignored, of a
  `pyproject.toml`, `pytest.toml`, `.pytest.toml`, `pytest.ini`,
  `.pytest.ini`, `tox.ini` or `setup.cfg`: a key that sets which tests
  pytest collects. Trigger: any new or edited pytest config.
- In every `.py`, `.pyi` and `.ipynb` file and one with a Python shebang,
  `tests/guards` fails a line `PYTEST_DESELECT` matches: a hook whose name
  holds `collect`, `pytest_deselected`, `pytest_runtest_protocol`,
  `pytest_runtest_call`, `pytest_runtestloop` or `pytest_pyfunc_call`, a
  write to a `config.option` member, `outcome`, `exitstatus`,
  `testsfailed` or `__test__`, `force_result` or `force_exception`.
  `python_marks` fails a `collect_ignore` or `collect_ignore_glob` name in
  every `.py` file. Trigger: any new or edited Python file or notebook.
- In a `vitest.config.*`, `vite.config.*` or `vitest.workspace.*` file and
  each file one imports by relative path, `vitest_collection` fails a
  `test` key, quoted or shorthand, not set to an object, and among that
  object's own keys a spread or a `VITEST_COLLECTION` key (`include`,
  `exclude`, `dir`, `root`, `testNamePattern`, `projects`, `workspace`).
  `tests/guards` fails a `package.json` script, and an `.npmrc`
  `node-options` line, matching `NODE_TEST_SELECTION` (`--test-` and
  `name-pattern`, `skip-pattern`, `only`, `shard` or `rerun-failures`, or a
  `--config-file`), and a `node.config.json` line matching
  `NODE_CONFIG_SELECTION`: one of those five names, `test-` or not,
  quoted as a key. Trigger: any new or edited Vitest or Vite config,
  `package.json`, `.npmrc` or `node.config.json`.
- Every test target runs: `tests/guards` fails a `.xcscheme` or `.xctestplan`
  line matching `TEST_SELECTION_XCODE` (a skipped testable, skipped or selected
  tests or tags, a target that is not enabled), and a `Cargo.toml` line
  `cargo_test_targets` finds: `autotests` under `[package]`, `test` under
  `[lib]`, `[[bin]]` or `[[test]]`, or `harness` under `[[test]]`, set to
  `false` in a table, dotted key, inline table or array of them. Trigger: any
  new or edited scheme, test plan or `Cargo.toml`.
<!-- audited: 48f93d61d3e8 -->
