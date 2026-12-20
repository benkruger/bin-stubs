# Authored File Size

Every authored text file stays at or under 65,536 bytes; `tests/guards`
fails a larger one.

## The Rule

- Split a file nearing the cap by responsibility, each part with its own
  twin test; never raise the cap.
- Exempt only a generated lockfile, in `GENERATED_NAMES`, or an exact path
  in `EXEMPT_PATHS`.
<!-- audited: 7dd899c34a44 -->
