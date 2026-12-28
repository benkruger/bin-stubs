#!/usr/bin/env bash

hold_back() {
  local repo="$1" name="$2"
  mkdir -p "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "pins=$name" "revisit=$(date +%F)" >"$repo/checks/$name"
  chmod +x "$repo/checks/$name"
}
