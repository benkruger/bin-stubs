# Temp Files

All temp work lives in the branch's folder under `/tmp`.

## The Rule

- Outside `test/`, get every temp file and folder from `bin/lib/tmp.sh`;
  `test/run` fails the rest.
- Leave deleting them to `bin/lib/tmp.sh`, `bin/start` and `bin/cleanup`.
<!-- audited: 2bff67bae8d4 -->
