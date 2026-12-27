#!/usr/bin/env bash

export NODE_WARNINGS='npm warn|\(node:[0-9]+\) |^Warning: |^\[svelte\] '

printed_warning() {
  grep -vE '\(node:[0-9]+\) (\[[^]]+\] )?ExperimentalWarning: ' "$2" | grep -iE "$1" >/dev/null
}

app_build() {
  local log said
  jq -e '(.scripts.build // "") != ""' package.json >/dev/null || return 0
  log="$(tmp_file bin-app-build)"
  npm run build 2>&1 | tee "$log" || return 1
  said="$(awk '{ gsub(/\033\[[0-9;]*m/, "") }
    /^\[[A-Z]+(_[A-Z]+)+\] / && !/^\[PLUGIN_TIMINGS\] /' "$log")"
  [ -n "$said" ] || return 0
  printf '%s\n' "bin/build: the app's build printed a warning; a warning fails the gate:" "$said" >&2
  return 1
}
