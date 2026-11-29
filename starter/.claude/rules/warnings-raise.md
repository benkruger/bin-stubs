# Warnings Raise

No Python code or pytest setting silences a warning.

## The Rule

- A `filterwarnings`, `simplefilter` or `catch_warnings` call whose quoted
  `ignore`, `always`, `default`, `once` or `module` action sits on the
  call's line fails the `BANNED_SUPPRESSIONS` scan
  `no-lint-exceptions.md` names. In a `.py` or `.pyi` file, a file with a
  Python shebang and a notebook's code cells, `python_silencers` reads
  code and the replacement fields of f- and t-strings, every other string
  and comment blanked and a backslash line join read as a space, and
  `tests/guards` fails each other warnings filter it finds:
  - a `filterwarnings`, `simplefilter` or `catch_warnings` call that takes
    a `*` or `**` argument, or whose action, read across lines from the
    `action` keyword or, bar `catch_warnings`, the first positional
    argument, is neither `None` nor a string, r, b or u prefix allowed,
    that is `error` or `error:` and a rest; a `filterwarnings` call on
    anything but the `warnings` module, an alias or nothing, such as
    `mark.filterwarnings`, with any positional argument not such a string;
  - one of those three names not called, bar one right after `def` or not
    renamed in a `from warnings` or `from _warnings` import list;
    `resetwarnings`, `_setoption` and `_add_filter`; in a file that imports
    `warnings` or `_warnings`, any use of that module or an alias it is
    imported as other than its import, a keyword argument of that name, or
    a read or call of `warn`, `warn_explicit`, `WarningMessage`,
    `deprecated`, `formatwarning`, `showwarning` or those three; in a
    `from warnings` or `from _warnings` import list, `*` and any other name;
  - a string, bar an f- or t-string, that is `warnings` or `_warnings`
    passed to `import_module`, `__import__` or a `modules` subscript; one
    of those six names, alone or after `warnings.`; `warnings.filters` or
    `warnings.warn`; and a `filters` or `warn` string right after the
    module or an alias and a comma.

  Trigger: any new or edited Python file or notebook.
- `tests/guards` fails a `filterwarnings` key, whatever its value, in
  pytest's section of a `pyproject.toml`, `pytest.toml`, `.pytest.toml`,
  `pytest.ini`, `.pytest.ini`, `tox.ini` or `setup.cfg`. Trigger: any new
  or edited pytest config.
<!-- audited: 6b5381f2c237 -->
