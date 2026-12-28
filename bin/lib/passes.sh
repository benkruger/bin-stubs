#!/usr/bin/env bash

PASSES_DIR="$(git rev-parse --path-format=absolute --git-common-dir)/ci-passes"
PASSES_REPORT_TO="${PASSES_REPORT:-}"
unset PASSES_REPORT

passes_held() {
  local hash="$1" step held=()
  shift
  for step in "$@"; do
    [ -f "$PASSES_DIR/$step-$hash" ] || return 1
    held+=("$PASSES_DIR/$step-$hash")
  done
  touch "${held[@]}"
  [ -z "$PASSES_REPORT_TO" ] || printf 'held %s\n' "${held[@]}" >>"$PASSES_REPORT_TO"
}

pass_save() {
  mkdir -p "$PASSES_DIR"
  : >"$PASSES_DIR/$1-$2"
  [ -z "$PASSES_REPORT_TO" ] || printf 'saved %s\n' "$PASSES_DIR/$1-$2" >>"$PASSES_REPORT_TO"
}

pass_unsaved() {
  [ -z "$PASSES_REPORT_TO" ] || printf 'unsaved %s\n' "$1" >>"$PASSES_REPORT_TO"
}

passes_save() {
  local hash="$1" step save=pass_save
  shift
  [ "$(tree_hash)" = "$hash" ] || save=pass_unsaved
  for step in "$@"; do
    "$save" "$step" "$hash"
  done
  [ "$save" = pass_save ]
}

passes_clean() {
  [ ! -d "$PASSES_DIR" ] || find "$PASSES_DIR" -type f -exec rm -f {} +
}

passes_prune() {
  [ ! -d "$PASSES_DIR" ] || find "$PASSES_DIR" -type f -mtime +30 -exec rm -f {} +
}
