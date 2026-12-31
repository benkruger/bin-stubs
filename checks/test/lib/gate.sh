#!/usr/bin/env bash

gate_repo() {
  repo="$(new_repo)"
  keep "$repo"
  app="$(cd "$repo" && pwd)/app"
  gate_helpers "$app/bin"
}

gate_helpers() {
  mkdir -p "$1/lib"
  cp "$BIN_STUBS"/shell/bin/lib/{app,gate,twins}.sh "$1/lib/"
}

gate_script() {
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\${BASH_SOURCE[0]}\")/lib/app.sh\""
    cat
  } >"$1"
  chmod +x "$1"
}

helper_probe() {
  local dir="$1" lib="$2"
  shift 2
  bash -c 'set -euo pipefail; . "$1"; root="$2"; cd "$root"; other_apps; . "$3"; shift 3; "$@"' _ \
    "$BIN_STUBS/${lib%%/*}/bin/lib/app.sh" "$dir" "$BIN_STUBS/$lib" "$@"
}
