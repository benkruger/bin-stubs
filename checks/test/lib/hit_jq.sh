#!/usr/bin/env bash
args=("$@") left=0
if [ -f "$HITS.jq-seen" ]; then
  while IFS= read -r spot; do
    args=("${args[@]//" s_(\"$spot\")|"/}")
  done <"$HITS.jq-seen"
fi
for arg in "${args[@]}"; do
  [[ "$arg" != *' s_("'* ]] || left=1
done
[ "$left" -eq 1 ] || exec jq "${args[@]}"
exec 3>&1
jq "${args[@]}" 2>&1 >&3 | awk -v hits="$HITS" '
  /^\["DEBUG:","spot [0-9.]+"\]$/ {
    if (!seen[$0]++) {
      spot = substr($0, 17, length($0) - 18)
      print spot >> hits
      print spot >> (hits ".jq-seen")
    }
    next
  }
  { print > "/dev/stderr" }' 3>&-
exit "${PIPESTATUS[0]}"
