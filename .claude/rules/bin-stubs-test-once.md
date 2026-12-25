# Test Once

Each behavior is tested in one place.

## The Rule

- Extend the test that already has the behavior.
- Test code in `bin/lib/`, and a script two languages share byte for
  byte, in full in one language only.
- Give every other language only what `PER_LANGUAGE` in
  `test/lib/language.sh` lists.
<!-- audited: 8a9ff6923884 -->
