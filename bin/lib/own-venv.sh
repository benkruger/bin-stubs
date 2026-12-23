#!/usr/bin/env bash

# shellcheck source=apps.sh
. "${BASH_SOURCE[0]%/*}/apps.sh"
# shellcheck source=workspace.sh
. "${BASH_SOURCE[0]%/*}/workspace.sh"

own_venvs() {
  local copy="$1" bin="$2" name app lang
  while IFS= read -r name; do
    app="$(cd "$copy/$name" && pwd)"
    lang="$(app_language "$app")" || continue
    [ "$lang" = python ] || continue
    [ -e "$(workspace_home uv "$app")/.venv" ] || continue
    (cd "$app" && APP_DIR="$app" "$bin/_$lang/dependencies" --locked) >/dev/null 2>&1 </dev/null || true
  done < <(
    echo .
    app_folders "$copy"
  )
}
