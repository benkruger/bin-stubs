---
paths:
  - "**/{app,bin,src,lib}/**"
---
# Outside Input

Check a value from outside the program once, where it comes in: its shape,
size and range.

## The Rule

- Check a value that has a known list, as a state or a sort column, against
  that list.
- Pass a command its arguments as a list.
- Escape a value for the place it lands, as SQL, HTML or a URL, with that
  place's own tool.
- Build a path from a value only once it is known to be one plain name.
<!-- audited: 77a91c2609f8 -->
