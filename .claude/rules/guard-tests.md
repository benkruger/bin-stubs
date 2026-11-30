# Guard Tests

Every standard this repo holds itself to, and ships to other repos, has a
check that fails when the standard breaks, and `bin/ci` runs it.

## The Rule

- This repo is a shell app at its root, and its checks are its twin
  tests and `test/run`, laid out and run as
  `shell/.claude/rules/shell-standards.md` states. Trigger: any new or
  moved check.
- `starter/tests/guards` is the one guard suite, and
  `starter/.claude/rules/guard-tests.md` states that `tests/run` runs it
  and pins its caps; this repo runs it through `starter/tests/run`.
  This repo's `.claude/hooks/`, `.claude/skills/` and `rule-authoring.md`
  are symlinks to the starter's; `test/run` fails any one that is not. Its
  `.claude/settings.json` is the starter's less the denies on editing the
  gate that `settings_findings` lists; `test/run` fails a starter
  settings file missing one of those denies, and this repo's settings
  file when it is not the starter's less them. Trigger: any change to
  either settings file, to `.claude/hooks/`, `.claude/skills/` or
  `rule-authoring.md`.
- The twin of the `require-bin` hook feeds it commands it must block and
  commands it must allow, and the twin of `bin/commit` drives `bin/commit`
  through every refusal with a stand-in `claude`; each twin fails a
  command or refusal handled otherwise. Trigger: any change to the
  `require-bin` hook or `bin/commit`.
- The twin of `starter/tests/run` copies `starter/` and every language's
  rules into a throwaway repo, proves the guards pass there through
  `bin/ci`, and proves each check fails on a planted violation, and fails
  when either proof does not hold. Trigger: any change to
  `starter/tests/run` or `starter/tests/guards`.
- A new script or helper lands with its check, and a new check lands with
  the planted violation that proves it. Trigger: any change that adds a
  script, helper or check under `starter/` or `bin/`.
- A check never contains a token it bans; it builds the token at run time.
<!-- audited: 49b54d1270a5 -->
