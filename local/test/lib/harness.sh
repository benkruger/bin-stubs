#!/usr/bin/env bash

LOCAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export PATH="$LOCAL/commands:$PATH"
export OWN_GROUP=(perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV")
unset BIN_TMP_HOME BIN_TMP_RUN BIN_TMP_OWNER

say() { SAY="$1"; }

die() {
  echo "FAIL: $SAY: $*" >&2
  [ ! -f "${LAST_LOG:-}" ] || cat "$LAST_LOG" >&2
  exit 1
}

run_log() {
  LAST_LOG="$(mktemp "$WORK/run-log.XXXXXX")"
  LAST_RC=0
  "$@" >"$LAST_LOG" 2>&1 || LAST_RC=$?
}

assert_rc() { [ "$LAST_RC" -eq "$1" ] || die "exit $LAST_RC, expected $1 — $2"; }

assert_eq() { [ "$1" = "$2" ] || die "expected [$2] got [$1] — $3"; }

expect_ok() {
  run_log "$@"
  assert_rc 0 "$*"
}

at() {
  (
    cd "$1" || exit
    shift
    "$@"
  )
}

with_lib() {
  local lib="$1"
  shift
  (
    # shellcheck source=/dev/null
    . "$LOCAL/lib/$lib.sh"
    "$@"
  )
}

home_of() { at "$1" with_lib tmp tmp_home; }

message() {
  printf '%s\n\ntl;dr\n\nA test needs it.\n\n- notes.md: One more line.\n' "$1"
}

saying() {
  mkdir -p "${1%/*}"
  printf '%s\n' '#!/usr/bin/env bash' "${@:2}" >"$1"
  chmod +x "$1"
}

answering() {
  saying "$1/$2" "if [ \"\${1:-}\" = \"$3\" ]; then" "  $4" '  exit 0' 'fi' "exec \"$(command -v "$2")\" \"\$@\""
}

litter() { printf '%s\n' "$1" >>"$WORK/litter"; }

left_in() {
  [ ! -d "$1" ] || (cd "$1" && find . -mindepth 1 | LC_ALL=C sort | tr '\n' ' ')
}

sweep_work() {
  local path
  while IFS= read -r path; do
    rm -rf "$path"
  done < <(find "$WORK" -name litter -type f -exec cat {} +)
  rm -rf "$WORK"
}

empty_repo() {
  local d
  d="$(mktemp -d "$WORK/repo.XXXXXX")"
  git -C "$d" init -q -b main
  git -C "$d" config user.email local@example.com
  git -C "$d" config user.name local
  printf '%s\n' "$d"
}

save() {
  git -C "$1" add -A
  git -C "$1" commit -q -m "$2"
}

new_repo() {
  local d name
  d="$(empty_repo)"
  saying "$d/bin/ci" 'set -euo pipefail' "cd \"\$(dirname \"\$0\")/..\"" 'for check in checks/*; do' \
    "  [ -d \"\$check\" ] || [ ! -x \"\$check\" ] || \"\$check\"" 'done'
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

slow_to_stop() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
mktemp "$TMPDIR/a-tool-left-this.XXXXXX" >/dev/null
trap 'sleep 1; exit 0' TERM
sleep 60 &
printf '%s\n' "$$" "$!" "$PPID" >>"$PIDS"
wait
EOF
  chmod +x "$1"
}

stopped_clean() {
  local what="$1" repo="$2" started="$3" home pid rc=0 tries=0
  home="$(home_of "$repo")"
  litter "${home%/*}"
  export PIDS="$WORK/stopped.pids"
  (cd "$repo" && exec "${OWN_GROUP[@]}" "$what" "${@:4}") <&0 >/dev/null 2>&1 &
  pid=$!
  until [ -f "$PIDS" ] && [ "$(wc -l <"$PIDS")" -ge "$started" ]; do
    kill -0 "$pid" 2>/dev/null || die "$what exited before its work started"
    tries=$((tries + 1))
    [ "$tries" -le 600 ] || die "$what did not start its work in 60s"
    sleep 0.1
  done
  kill -TERM -- "-$pid"
  wait "$pid" || rc=$?
  assert_eq "$rc" 130 "the exit of $what after a stop"
  ! ps -o pid= -p "$(paste -sd, - <"$PIDS")" >/dev/null || die "$what returned with its work still running"
  unset PIDS
  [ -z "$(left_in "$home")" ] || die "$what left temp files after a stop: $(left_in "$home")"
}

fake_claude() {
  export CLAUDE_LOG="$WORK/claude.log"
  cat >"$WORK/claude-answer" <<'EOF'
cat >"$CLAUDE_LOG.prompt"
echo "audit $*" >>"$CLAUDE_LOG"
if [ "${FAKE_AUDIT:-}" = none ]; then
  echo '{"type":"result","is_error":false}'
else
  printf '{"type":"result","is_error":false,"structured_output":{"findings":%s}}\n' "${FAKE_AUDIT:-[]}"
fi
EOF
  saying "$WORK/fake-claude/claude" 'set -euo pipefail' "$(<"$WORK/claude-answer")"
  export PATH="$WORK/fake-claude:$PATH"
}

sessions() { cut -d ' ' -f 1 "$CLAUDE_LOG" | tr '\n' ' '; }

run_test() {
  WORK="$WORK/$1"
  mkdir "$WORK"
  cd "$WORK" || return
  "$1"
}

run_tests() {
  local name failed=0 pids=() i=0
  WORK="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/tests.XXXXXX")" && pwd -P)"
  trap sweep_work EXIT
  set -o errtrace
  shopt -s inherit_errexit
  trap 'echo "FAIL: ${SAY:-setup}: line $LINENO exited $?: $BASH_COMMAND" >&2' ERR
  for name in "$@"; do
    run_test "$name" >"$WORK/$name.log" 2>&1 &
    pids+=("$!")
  done
  for name in "$@"; do
    wait "${pids[$i]}" || failed=1
    cat "$WORK/$name.log"
    i=$((i + 1))
  done
  return "$failed"
}
