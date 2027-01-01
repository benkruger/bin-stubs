---
paths:
  - "**/*.{py,html,jinja,j2}"
---
# Python Patterns

Turn outside data into a dataclass where it comes in.

## The Rule

- Give a JSON field its default with an `is None` check.
- Count calendar days between `date` values.
- Release what `held-resources.md` names with a `with` block.
- Escape as `outside-input.md` says with `tojson` in a Jinja script and
  `urlencode` in a Jinja URL.
<!-- audited: 8476b2fb00d9 -->
