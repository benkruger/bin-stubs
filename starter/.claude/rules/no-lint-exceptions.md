# No Lint Exceptions

Every linter rule stays on except one only a comment can satisfy; a finding
is fixed in the code it flags, never silenced.

## The Rule

- Every finding a gate tool reports, warnings included, is fixed by changing
  the code it flags; `bin/ci` fails while one stands. Trigger: any finding.
- A lint configuration file, or a symlink by its name, passes the check
  `tests/guards` runs for its tool, whatever table or quoting form a key
  takes. Biome: top-level keys in `BIOME_KEYS`; `linter` only `enabled`, true,
  and `rules`: `preset` `all` and a group in `BIOME_GROUPS` at `error`; `files`
  keys in `BIOME_FILES_KEYS`; `formatter` keys in `BIOME_FORMATTER_KEYS`,
  enabled true; `assist` only `enabled` and `actions`, each on. RuboCop: no
  `<%` anywhere; top-level keys in `RUBOCOP_KEYS`, or any other key set only to
  `Enabled: true`, bar `Style/Documentation`, which may be `Enabled: false`;
  `AllCops` keys in `RUBOCOP_ALLCOPS_KEYS`, NewCops enable; `require` and
  `plugins` gem names. Ruff: keys in `RUFF_KEYS`, lint keys in
  `RUFF_LINT_KEYS`, any `format` key. mypy: `[tool.mypy]` keys in `MYPY_KEYS`,
  no plugin from the app's own code. `.shellcheckrc` or `shellcheckrc`: each
  directive in `SHELLCHECKRC_KEYS`. ESLint: no `linterOptions`, every `rules`
  entry a bare `error` or `2`, with no options, in an object literal, imports
  only from `ESLINT_PACKAGES`. Cargo: warn, deny or forbid for every lint in a
  `[lints]` entry; no `-A`, `--allow` or `--cap-lints` in a config's
  `rustflags`. swift-format: every rule true. rustfmt: on for every file.
  A markdownlint, Clippy or Brakeman config, `brakeman.ignore`, a `.rubocop`
  options file and a `.prettierignore` fail outright: those tools run on
  defaults, on every file, with the options `bin/lint` passes. So do `mypy.ini`,
  `.mypy.ini` and a `[mypy` section in `setup.cfg`: mypy's settings live in
  `pyproject.toml`. Trigger: any new or edited lint or format config file.
- Code reaches every linter unsilenced: `tests/guards` fails each suppression
  `BANNED_SUPPRESSIONS` names (the one-line Ruby warning-offs `ruby-warnings.md`
  names, Ruff's, isort's and formatters' skip and off directives, the one-line
  warnings filters `warnings-raise.md` names), and `rust_quiet_attrs` each Rust
  attribute `RUST_QUIET_ATTRS` matches: one that allows or expects a lint,
  ignores a test, skips rustfmt, is `coverage(…)` or names a word starting
  `coverage` in a `cfg` or `cfg_attr`, bar one of just a predicate and a
  `feature(…)`, and a `cfg!` naming such a word. Trigger: any edit to a file a
  scan reads.
<!-- audited: edf9058823ba -->
