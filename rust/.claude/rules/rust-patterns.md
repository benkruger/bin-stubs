---
paths:
  - "**/*.rs"
---
# Rust Patterns

Give each state its own enum variant, and name every variant in a `match` on
your own enum.

## The Rule

- Release what `held-resources.md` names, and a terminal mode, in a `Drop`
  guard.
- Count and cut text by `chars()`.
- Print an error in `main` with `{}` instead of returning it.
<!-- audited: c3f50267b23e -->
