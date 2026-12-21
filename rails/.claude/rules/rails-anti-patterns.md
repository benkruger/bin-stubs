---
paths:
  - "**/*.{rb,rake,erb}"
---
# Rails Anti-Patterns

Write Rails code by these patterns.

## The Rule

- Use `map(&:id)` on a loaded relation, not `pluck(:id)`.
- Re-assert each invariant filter (tenancy, active, visibility) on every
  branch of an `.or`.
- Scope child lookups and lists to active parents where parents soft-delete.
- Add a new PII field to `filter_parameters`; serve unmasked PII with
  `Cache-Control: no-store`.
- Wrap a LIKE term in `sanitize_sql_like`.
- Scope a `before_validation` default `on: :create` on a model updated
  after creation.
- Leave a field a callback fills from `Current` to the callback.
- Use a `method_missing` dynamic finder over a new finder method.
- Prefix a top-level constant with `::` inside deep module nesting.
- Give each mailer action a preview per variant.
<!-- audited: dfc42d85a603 -->
