---
paths:
  - "**/*.{swift,pbxproj,xcscheme,xctestplan,xcconfig}"
  - "**/.xcode-version"
---
# iOS Standards

An iOS app passes swift-format and its tests at 100% line coverage, with
every compiler warning an error.

## The Rule

- Each Xcode target sets `SWIFT_TREAT_WARNINGS_AS_ERRORS` and
  `GCC_TREAT_WARNINGS_AS_ERRORS` to YES; `bin/build` fails the rest.
- Coverage stays on for every target; `tests/guards` fails the rest.
- `.xcode-version` pins Xcode.
- The one comment kept is a `// swift-tools-version:` line.
<!-- audited: e86f3e0c0b26 -->
