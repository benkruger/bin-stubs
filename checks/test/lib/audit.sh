#!/usr/bin/env bash

AUDIT_SKILL=".claude/skills/full-audit"

copy_finder() {
  mkdir -p "$WORK/jscpd"
  cat >"$WORK/jscpd/jscpd" <<'EOF'
#!/usr/bin/env bash
while [ "$1" != --output ]; do shift; done
printf '%s' '{"duplicates": [{"firstFile": {"name": "bin/tool", "startLoc": {"line": 1}, "endLoc": {"line": 9}},
  "secondFile": {"name": "bin/twice", "startLoc": {"line": 2}, "endLoc": {"line": 10}}},
  {"firstFile": {"name": "README.md", "startLoc": {"line": 1}, "endLoc": {"line": 9}},
  "secondFile": {"name": "bin/twice", "startLoc": {"line": 2}, "endLoc": {"line": 10}}}]}' >"$2/jscpd-report.json"
EOF
  chmod +x "$WORK/jscpd/jscpd"
  printf '%s\n' "$WORK/jscpd"
}

audited_repo() {
  local repo
  repo="$(new_repo)"
  mkdir -p "$repo/bin/_python" "$repo/tests/lib" "$repo/test/lib" "$repo/$AUDIT_SKILL"
  cat >"$repo/bin/tool" <<'PLANT'
#!/usr/bin/env bash
used() { echo hi; }
idle() { die "used by $(used)"; }
by_name_all() { warn "never idle"; }
used
"by_name_$1"
layer() {
  used "$@"
}
layer
PLANT
  cat >"$repo/bin/_python/ci" <<'PLANT'
#!/usr/bin/env bash
tally() { used "$1"; }
by_name_one() { used "$1"; }
by_name_two() { used one; }
used || tally
PLANT
  printf '%s\n' '#!/usr/bin/env bash' 'tally() { echo hi; }' >"$repo/bin/tally"
  printf '%s\n' '#!/usr/bin/env bash' 'test_twice() { used; }' >"$repo/test/lib/twice.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'echo hi' >"$repo/bin/twice"
  printf '%s\n' 'sub lonely { return 1 }' >"$repo/tests/lib/lists.pl"
  printf '%s\n' '#!/usr/bin/env bash' "cat <<'EOF'" 'planted() { echo hi; }' 'EOF' >"$repo/test/lib/plant.sh"
  printf '%s\n' 'def made(): ...' >"$repo/made.py"
  printf '%s\n' 'made.py linguist-generated' >>"$repo/.gitattributes"
  printf '%s\n' 'version = 1' >"$repo/uv.lock"
  printf '%s\n' '<svg/>' >"$repo/logo.svg"
  printf 'GIF\0' >"$repo/logo.gif"
  cat >"$repo/README.md" <<'PLANT'
# Tool

- **It never fails.**
  `bin/ci; always` fails a bad file; the rest pass. It runs
  twice.

```bash
never read
```

Nothing here.
PLANT
  printf '%s\n' '# Agents' '' 'Tests never sleep.' >"$repo/AGENTS.md"
  mkdir -p "$repo/.cursor/rules"
  printf '%s\n' '# Rule' '' 'Every script is strict.' >"$repo/.cursor/rules/strict.mdc"
  printf '%s\n' '- A settled finding.' >"$repo/.claude/not-a-bug.md"
  printf '%s\n' '- A settled finding.' >"$repo/$AUDIT_SKILL/not-a-bug.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m audited
  printf '%s\n' "$repo"
}
