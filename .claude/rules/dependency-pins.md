# Dependency Pins

A pin in this repo follows `starter/.claude/rules/dependency-pins.md`, and
the test apps `tests/run` builds count as part of this repo.

## The Rule

- A pin, as `starter/.claude/rules/dependency-pins.md` defines it, that a
  `seed_<language>` writes into a test app has its dated check in
  `checks/`; `tests/run` fails, in the apps `seed_typescript`,
  `seed_javascript`, `seed_python` and `seed_rails` write, a
  `package.json` `dependencies` or `devDependencies` spec other than
  `latest`, an override, a `Gemfile` gem with a version, indented or
  not, in either quote, or any double-quoted `pyproject.toml` string
  that opens with a name and holds `==`, `<`, `~=`, `!=` or `@` before
  any `;`, whose name no file in `checks/` holds as a `pins=<name>` line.
  Trigger: any change to how `tests/run` installs a test app's
  dependencies.
<!-- audited: 2ee755c2ba56 -->
