# Deleted Files

`bin/changed` counts a file deleted since the last commit as a change.

## The Rule

- `bin/changed` reads the deletions `deleted_paths` in `bin/lib/deletions.sh`
  lists. A language that tests its whole suite (Rust, iOS) runs it
  when the only change is a deletion; a language that pairs each source with
  a twin test (TypeScript, JavaScript, Python, Rails, shell) fails, as
  `deleted_twin_findings` reports, a source whose twin was deleted and a test
  whose source was deleted while no other source takes it as its twin.
  bin-stubs' twin tests fail a Rust or iOS `bin/changed` that skips its
  suite when only a file was deleted, a twin language whose `bin/changed`
  passes either deletion, and a TypeScript, JavaScript or Rails one that
  fails a source moved to another name its twin still maps to. Trigger: any
  change to a `bin/changed` or to `bin/lib/deletions.sh`.
<!-- audited: b489b900e931 -->
