---
paths:
  - "**/*.{swift,pbxproj,xcscheme,xctestplan,xcconfig}"
  - "**/.xcode-version"
---
# iOS Standards

An iOS app passes swift-format and its tests at 100% line coverage, with
every compiler warning an error.

## The Rule

- Each Xcode target is in a shared scheme and sets
  `SWIFT_TREAT_WARNINGS_AS_ERRORS` and `GCC_TREAT_WARNINGS_AS_ERRORS` to
  YES, and `Package.swift` lowers no warning; `bin/build` fails the rest.
- Coverage stays on for every target; `checks/bin/guards` fails the rest.
- `.xcode-version` pins Xcode.
- The one comment kept is a `// swift-tools-version:` line.
<!-- audited: 8de5b8c84064 -->
