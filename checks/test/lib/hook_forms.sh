#!/usr/bin/env bash

hook_answer() {
  trap - ERR
  cd "$BIN_STUBS" || return
  jq -n --arg c "$2" "{tool_input:{command:\$c}}" | "$BIN_STUBS/.claude/hooks/require-bin" >"$1" 2>&1
}

hook_answers() {
  local want="$1" says="$2" dir cmd rc i=0
  shift 2
  dir="$(mktemp -d "$WORK/answers.XXXXXX")"
  pool_open 8 "$dir/slots"
  for cmd in "$@"; do
    recorded "$dir/$i.rc" pooled hook_answer "$dir/$i.out" "$cmd" &
    i=$((i + 1))
  done
  wait
  i=0
  for cmd in "$@"; do
    LAST_LOG="$dir/$i.out"
    rc="$(cat "$dir/$i.rc")"
    [ "$rc" -eq "$want" ] || die "exit $rc, expected $want — require-bin on: $cmd"
    [ -z "$says" ] || grep -qF "$says" "$LAST_LOG" || die "require-bin did not say \"$says\" for: $cmd"
    i=$((i + 1))
  done
}

hook_blocks() { hook_answers 2 "Blocked: $1" "${@:2}"; }
