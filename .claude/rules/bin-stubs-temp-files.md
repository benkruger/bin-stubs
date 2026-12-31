# Temp Files

Outside `checks/test/`, `local/test/` and the `bin/` in an app's tests folder,
get every temp file and folder from the app's `bin/lib/app.sh`, or in
`local/commands/` from `local/lib/tmp.sh`; `checks/test/shared` fails the rest.
<!-- audited: b2986901262d -->
