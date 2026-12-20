# Temp Files

All temp work lives in the branch's folder under `/tmp`.

## The Rule

- Get every temp file and folder from `bin/lib/tmp.sh`; `tests/run` fails
  any other.
- Leave deleting them to `bin/lib/tmp.sh`, `bin/start` and `bin/cleanup`.
<!-- audited: ae39f40ca94d -->
