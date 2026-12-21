# Temp Files

All temp work lives in the branch's folder under `/tmp`.

## The Rule

- Get every temp file and folder from `bin/lib/tmp.sh`; `test/run` fails
  any other.
- Leave deleting them to `bin/lib/tmp.sh`, `bin/start` and `bin/cleanup`.
<!-- audited: 199833e511ec -->
