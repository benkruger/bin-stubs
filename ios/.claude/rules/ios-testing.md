---
paths:
  - "**/*.swift"
---
# iOS Testing

Write Swift that a test can reach in full and observe as it really runs.

## The Rule

- Test with Swift Testing, not XCTest.
- Limit a test with `.timeLimit(.minutes(n))`.
- Move logic out of `@State` into an `@Observable` view model
  (`@unchecked Sendable`), and test that.
- Pass a method reference to `Button(action:)`, not an inline closure.
- Keep every `.sheet`, `.fullScreenCover` and `.navigationDestination`
  that names an extracted view's types in the original body.
- Send a query through `queryItems`, not `appendingPathComponent`, and
  assert on `url.query`.
- Declare an optional JSON field `var`, not `let = nil`.
- Wire an injected closure, as `openURL`, to the real SwiftUI environment
  value in `.onAppear`.
<!-- audited: 3ec82fb19c04 -->
