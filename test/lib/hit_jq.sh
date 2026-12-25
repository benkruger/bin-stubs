#!/usr/bin/env bash
exec 3>&1
jq "$@" 2>&1 >&3 | awk -v hits="$HITS" '
  /^\["DEBUG:","spot [0-9.]+"\]$/ { if (!seen[$0]++) print substr($0, 17, length($0) - 18) >> hits; next }
  { print > "/dev/stderr" }' 3>&-
exit "${PIPESTATUS[0]}"
