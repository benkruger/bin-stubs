# iOS Standards

An iOS app passes swift-format and its tests at 100% line coverage, with
every compiler warning an error.

## The Rule

- Each Xcode target sets `SWIFT_TREAT_WARNINGS_AS_ERRORS` and
  `GCC_TREAT_WARNINGS_AS_ERRORS` to YES; `bin/build` fails the rest.
- `.xcode-version` pins Xcode.
<!-- audited: 95c10f2d8a78 -->
