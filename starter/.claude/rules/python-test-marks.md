# Python Test Marks

A Python test stays unmarked under any name its marks are imported or set as.

## The Rule

- `python_marks` parses every `.py` file with Python's `ast`, run by the
  interpreter `uv python find` names or else `python3`, its parse warnings
  kept off the scan's output, and reads a name an import binds, or an
  assignment, annotated or chained, binds to a value that reads under
  `pytest` or `unittest` and does not start with the name it binds, as what
  it is bound to; an unbound `mark` reads as `pytest.mark`, `_pytest`,
  `_pytest.outcomes` and `_pytest.skipping` as `pytest`, `MARK_GEN` from
  `_pytest.mark` or `_pytest.mark.structures` as `pytest.mark`, and
  `unittest.case` as `unittest`. `tests/guards` fails as a test that does
  not run each line holding a name or attribute that reads as, or as a
  member of, `pytest.mark.skip`, `skipif` or `xfail`; `pytest.skip`,
  `xfail`, `importorskip`, `Skipped` or `XFailed`; `unittest.skip`,
  `skipIf`, `skipUnless`, `expectedFailure` or `SkipTest`; any `skipTest`
  attribute; a `SkipTest` name;
  and a decorator of a `def` or `class` named `skip`, `skipIf`,
  `skipUnless` or `expectedFailure` that nothing binds. It fails a file
  Python cannot parse, naming the Python version, and fails when neither
  interpreter is installed. Trigger: any new or edited `.py` file.
<!-- audited: 277b9097aa04 -->
