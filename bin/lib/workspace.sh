#!/usr/bin/env bash

workspace_home() {
  local kind="$1" app top at home=""
  app="$(cd "$2" && pwd -P)"
  if top="$(git -C "$app" rev-parse --show-toplevel 2>/dev/null)"; then
    top="$(cd "$top" && pwd -P)"
    at="$app"
    while [ "$at" != "$top" ] && [ "${at#"$top"/}" != "$at" ]; do
      at="${at%/*}"
      case "$kind" in
        npm)
          jq -e 'has("workspaces")' "$at/package.json" >/dev/null 2>&1 || continue
          home="$(cd "$app" && npm prefix 2>/dev/null)" || home=""
          ;;
        uv)
          [ -f "$at/pyproject.toml" ] || continue
          home="$(cd "$app" && uv workspace dir 2>/dev/null)" || home=""
          ;;
      esac
      break
    done
  fi
  if [ -n "$home" ] && [ "$home" != "$app" ] && { [ "$home" = "$top" ] || [ "${home#"$top"/}" != "$home" ]; }; then
    printf '%s\n' "$home"
  else
    printf '%s\n' "$2"
  fi
}

packages_home() {
  local kind="$1" root="$2"
  if [ "${FLOW_CHECKED_APP:-}" = "$root" ] && [ -n "${FLOW_PACKAGES_HOME:-}" ]; then
    printf '%s\n' "$FLOW_PACKAGES_HOME"
  else
    workspace_home "$kind" "$root"
  fi
}

node_bin() {
  local home="$PWD"
  if [ ! -e "$PWD/node_modules/.bin/$1" ]; then
    home="$(packages_home npm "$PWD")"
  fi
  printf '%s\n' "$home/node_modules/.bin/$1"
}

install_once() {
  local key rc=0
  key="$(git hash-object --stdin <<<"$1")"
  shift
  if [ -z "${FLOW_INSTALLS:-}" ]; then
    "$@"
    return
  fi
  if mkdir "$FLOW_INSTALLS/$key" 2>/dev/null; then
    "$@" || rc=$?
    printf '%s\n' "$rc" >"$FLOW_INSTALLS/$key/rc.new"
    mv "$FLOW_INSTALLS/$key/rc.new" "$FLOW_INSTALLS/$key/rc"
  else
    until [ -f "$FLOW_INSTALLS/$key/rc" ]; do
      sleep 0.2
    done
    rc="$(<"$FLOW_INSTALLS/$key/rc")"
    [ "$rc" -eq 0 ] || echo "packages: the install this app shares with another failed" >&2
  fi
  return "$rc"
}
