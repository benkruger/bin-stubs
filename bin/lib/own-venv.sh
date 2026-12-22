#!/usr/bin/env bash

# shellcheck source=apps.sh
. "${BASH_SOURCE[0]%/*}/apps.sh"

own_venvs() {
  local copy="$1" bin="$2" venv app lang
  while IFS= read -r -d '' venv; do
    app="$(cd "${venv%/*}" && pwd)"
    lang="$(app_language "$app")" || continue
    [ "$lang" = python ] || continue
    (cd "$app" && APP_DIR="$app" "$bin/_$lang/dependencies" --locked) >/dev/null 2>&1 </dev/null || true
  done < <(find "$copy" -name node_modules -prune -o -name .venv -print0 -prune)
}
