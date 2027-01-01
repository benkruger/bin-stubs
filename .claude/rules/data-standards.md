---
paths:
  - "**/*.sql"
  - "**/{migrate,migrations}/**"
---
# Data Standards

Change the schema and its data only through the release files in `data/`.

## The Rule

- Put a schema change in `release-ddl.sql` and a data change in
  `release-dml.sql`.
- Put a data change that a schema change waits on in `release-ddl.sql`, above
  it.
- Read the schema in `structure.sql`, which only a deploy writes.
- Write each statement so that a second run changes nothing, and run
  `bin/migrate` twice to prove it.
<!-- audited: 57a886b8746e -->
