#!/usr/bin/env bash

export NODE_WARNINGS='npm warn|\(node:[0-9]+\) |^Warning: '

printed_warning() {
  local said id
  said="$(grep -vE '\(node:[0-9]+\) (\[[^]]+\] )?ExperimentalWarning: ' "$2" | grep -iE "$1")" || return 1
  while IFS= read -r id; do
    if git grep -qE --untracked -e "node:${id}[\\\\]?\\)" -- :/ 2>/dev/null; then
      said="${said//"(node:$id)"/}"
    fi
  done < <(grep -oE '\(node:[0-9]+\)' <<<"$said" | tr -dc '0-9\n' | sort -u)
  grep -qiE "$1" <<<"$said"
}
