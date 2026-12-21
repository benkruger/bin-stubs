---
paths:
  - "**/e2e/**"
  - "**/playwright.config.*"
---
# E2E

The end-to-end suite touches only what it made, and a full `bin/qa` is
its bar.

## The Rule

- Run against a disposable clone, never the developer's database, a real
  bucket or an outside host.
- Stub an outside integration behind a flag and a non-production check,
  never with a fake in test config.
- Keep the specs that change one shared fixture record in one file,
  self-cleaning tests first.
- Read `test-results/` as mid-suite state, never the starting state.
- Cut a spec to its unique UI, setting up with cookies or SQL, and keep a
  mutating test's cleanup; then run a full `bin/qa` before the next spec.
- Judge duration by a full `bin/qa`.
<!-- audited: 8d8333e5cd03 -->
