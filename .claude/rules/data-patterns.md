---
paths:
  - "**/*.sql"
  - "**/{app,src,lib}/**"
---
# Data Patterns

Keep every row true for each query that reads it.

## The Rule

- Shape a new table like the newest ones in `data/structure.sql`.
- In raw SQL, repeat the filters, checks and derived fields the app adds.
- Retire a row by its `active` flag.
- Order rows by `id`.
- Hold "only one" with a unique index.
- Merge into a `jsonb` column.
- When you rename or remove a stored value, change its history rows too.
<!-- audited: 3582a6ab6bab -->
