# Authored File Size

Every authored text file stays at or under 65,536 bytes;
`checks/bin/guards` fails a larger one.

## The Rule

- Split a file nearing the cap by responsibility, each part with its own
  twin test; never raise the cap.
- Replace the file with a folder of its name, less its final extension
  and a trailing `_test`: the parts live only there, one class to a file,
  and no test file requires another.
- Exempt only a generated lockfile, in `GENERATED_NAMES`, Rails'
  `db/*schema.rb`, or a file the root `.gitattributes` marks
  `linguist-generated`, or `linguist-vendored` in an app's `public/` or
  `e2e/fixtures/`.
<!-- audited: 9addd2ed11cf -->
