---
paths:
  - "**/test/**"
---
# Rails Testing Gotchas

Build test state the way the app builds it.

## The Rule

- Keep a value that must survive a login flow in `cookies.encrypted[:key]`.
- Read through `record.reload.association`, not a raw `Model.where`.
- In a mailer test, fill every field its template references.
- Move a fixture through its lifecycle by the real action, not a direct
  write or `travel_to`.
- Build a legacy or invalid row with `save(validate: false)`; never loosen
  a production validator for a test.
- Name no test helper after a framework hook (`setup_fixtures`,
  `teardown_fixtures`, `before_setup`, `run`).
<!-- audited: c940aed369e0 -->
