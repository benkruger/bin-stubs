# Guard Tests

Every standard this repo holds itself to, and ships, has a check `bin/ci`
runs.

## The Rule

- This repo is a shell app at its root, its checks laid out as
  `shell/.claude/rules/shell-standards.md` states.
- `starter/tests/guards` is the one guard suite; `starter/tests/run` runs
  it on this repo.
- `.claude/hooks/`, `.claude/skills/` and `rule-authoring.md` link to the
  starter's, and `.claude/settings.json` is the starter's less the
  gate-edit denies `settings_findings` lists; `test/run` fails the rest.
- A new script, helper or check lands with a check and a planted violation
  it fails.
- A check builds each token it bans at run time.
<!-- audited: a91575fdf508 -->
