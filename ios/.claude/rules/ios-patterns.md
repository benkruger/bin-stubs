---
paths:
  - "**/*.swift"
---
# iOS Patterns

Write each SwiftUI view so that a test can reach all of its code.

## The Rule

- Move logic out of `@State` into a `@MainActor` `@Observable` view model.
- Pass a method reference to `Button(action:)`.
- Keep every `.sheet`, `.fullScreenCover` and `.navigationDestination`
  that names an extracted view's types in the original body.
- Wire an injected closure, as `openURL`, to the real SwiftUI environment
  value in `.onAppear`.
<!-- audited: 20bb9c9d68df -->
