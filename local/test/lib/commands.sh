#!/usr/bin/env bash

load stopping

new_repo() {
  local d name
  d="$(empty_repo)"
  saying "$d/bin/ci" 'set -euo pipefail' "cd \"\$(dirname \"\$0\")/..\"" 'for check in checks/*; do' \
    "  [ -d \"\$check\" ] || [ ! -x \"\$check\" ] || \"\$check\"" 'done'
  saying "$d/bin/dependencies"
  saying "$d/bin/_ci-timeout" "case \"\$1\" in" '  --machine) echo this-computer ;;' \
    "  --limit) awk '\$1 == \"this-computer\" { print \$2 }' \"\$2\" ;;" 'esac'
  saying "$d/checks/bin/guards" 'MAX_RULE_LINES=20' 'MAX_RULE_CHARS=2000' 'MAX_RULE_LINE_CHARS=80' \
    'OUTPUT_DIRS=(dist node_modules .venv .build)'
  mkdir -p "$d/checks/bin/lib" "$d/.claude/rules"
  cat >"$d/checks/bin/lib/markdown-findings.pl" <<'EOF'
for my $path (@ARGV) {
  open my $file, '<', $path;
  my $lines = () = <$file>;
  print "$path: $lines lines (cap $ENV{RULE_LINES})\n" if $lines > $ENV{RULE_LINES};
}
EOF
  printf 'bin-stubs 000000000000\n' >"$d/checks/copy-list"
  for name in rule-authoring guard-tests work-loop; do
    printf '# %s\n\nThe %s rule.\n' "$name" "$name" >"$d/.claude/rules/$name.md"
    stamp-rules "$d/.claude/rules/$name.md"
    printf '%s\t-\tevery\t.claude/rules/%s.md\t.claude/rules/%s.md\n' \
      "$(shasum -a 256 "$d/.claude/rules/$name.md" | cut -d ' ' -f 1)" "$name" "$name" >>"$d/checks/copy-list"
  done
  : >"$d/.apps"
  printf '%s/\n' dist node_modules .venv .build .worktrees >"$d/.gitignore"
  printf '# Notes\n' >"$d/notes.md"
  save "$d" init
  printf '%s\n' "$d"
}

with_origin() {
  git init -q --bare "$1-origin"
  git -C "$1" remote add origin "$1-origin"
  git -C "$1" push -q -u origin main
}

command_stopped() {
  local home
  home="$(home_of "$2")"
  at "$2" stopped_clean "$1" TERM "$home" "$3" "$1" "${@:4}"
}

fake_claude() {
  export CLAUDE_LOG="$WORK/claude.log"
  cat >"$WORK/claude-answer" <<'EOF'
cat >"$CLAUDE_LOG.prompt"
flags="$*"
while [ "$1" != --json-schema ]; do shift; done
kind=audit
clean='{"findings":[]}'
answer="${FAKE_AUDIT:+{\"findings\":$FAKE_AUDIT\}}"
if [[ "$2" == *'"rule_line"'* ]]; then
  kind=plan
  answer="${FAKE_REVIEW:-}"
fi
if [[ "$2" == *'"files"'* ]]; then
  kind=code
  clean="$(jq -c '{files: [.properties.files.items.properties.path.enum[] | {path: ., findings: []}]}' <<<"$2")"
fi
echo "$kind $flags" >>"$CLAUDE_LOG"
if [[ "$answer" == *none* ]]; then
  echo '{"type":"result","is_error":false}'
else
  printf '{"type":"result","is_error":false,"structured_output":%s}\n' "${answer:-$clean}"
fi
EOF
  saying "$WORK/fake-claude/claude" 'set -euo pipefail' "$(<"$WORK/claude-answer")"
  export PATH="$WORK/fake-claude:$PATH"
}

sessions() { cut -d ' ' -f 1 "$CLAUDE_LOG" | tr '\n' ' '; }

fake_claude
