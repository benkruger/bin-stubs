#!/usr/bin/env bash

reviewer() {
  local prompt="$1" schema="$2" out="$3"
  claude -p --output-format json --json-schema "$schema" \
    --setting-sources "" --no-session-persistence --permission-mode dontAsk \
    --tools Read,Glob,Grep --allowedTools Read Glob Grep \
    <"$prompt" >"$out/claude.out" 2>"$out/claude.err" || return 1
  jq -ce '.structured_output | objects' "$out/claude.out"
}
