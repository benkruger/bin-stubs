#!/usr/bin/env bash

hold_back() {
  local repo="$1" name="$2"
  saying "$repo/checks/$name" 'set -euo pipefail' "pins=$name" "revisit=$(date +%F)"
}
