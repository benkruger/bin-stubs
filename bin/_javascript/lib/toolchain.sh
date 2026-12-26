#!/usr/bin/env bash

# shellcheck source=../../lib/workspace.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/workspace.sh"

export NODE_DISABLE_COMPILE_CACHE=1
unset NODE_NO_WARNINGS npm_config_loglevel NPM_CONFIG_LOGLEVEL npm_config_node_options NPM_CONFIG_NODE_OPTIONS

node_options_kept() {
  local option skip=0 given=() kept=()
  read -r -a given <<<"${NODE_OPTIONS:-}"
  for option in ${given[@]+"${given[@]}"}; do
    if [ "$skip" -eq 1 ]; then
      skip=0
      continue
    fi
    case "$option" in
      --no-warnings | --no-deprecation | --disable-warning=* | --redirect-warnings=*) ;;
      --disable-warning | --redirect-warnings) skip=1 ;;
      *) kept+=("$option") ;;
    esac
  done
  printf '%s' "${kept[*]-}"
}
NODE_OPTIONS="$(node_options_kept)"
export NODE_OPTIONS

pm_version() {
  local name="$1" path link pkg found hops=0
  path="$(command -v "$name")" || return 1
  while [ -L "$path" ] && [ "$hops" -lt 40 ]; do
    link="$(readlink "$path")"
    case "$link" in
      /*) path="$link" ;;
      *) path="${path%/*}/$link" ;;
    esac
    hops=$((hops + 1))
  done
  pkg="${path%/bin/*}/package.json"
  if [ "$pkg" != "$path/package.json" ] && [ -f "$pkg" ] &&
    found="$(jq -r --arg name "$name" 'select(.name == $name) | .version // empty' "$pkg" 2>/dev/null)" &&
    [ -n "$found" ]; then
    printf '%s\n' "$found"
    return 0
  fi
  "$name" --version 2>/dev/null
}

toolchain_check() {
  local root="$1" home pin pinned active nvm_script options manager name version current
  [ "${FLOW_CHECKED_APP:-}" != "$root" ] || return 0
  home="$(packages_home npm "$root")"
  pin="$root/.nvmrc"
  [ -f "$pin" ] || pin="$home/.nvmrc"
  if [ ! -f "$pin" ]; then
    echo "toolchain: .nvmrc is missing; pin Node with: node --version | sed 's/^v//' > .nvmrc" >&2
    return 1
  fi
  pinned="$(tr -d '[:space:]' <"$pin")"
  if ! [[ "$pinned" =~ ^v?[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "toolchain: .nvmrc holds \"$pinned\", not a version; pin Node with: node --version | sed 's/^v//' > .nvmrc" >&2
    return 1
  fi
  pinned="${pinned#v}"

  active="$(node --version 2>/dev/null || true)"
  nvm_script="${NVM_DIR:-$HOME/.nvm}/nvm.sh"
  if [[ "${active#v}." != "$pinned".* ]] && [ -s "$nvm_script" ]; then
    options="$-"
    set +eu
    # shellcheck source=/dev/null
    . "$nvm_script"
    nvm use "$pinned" >/dev/null 2>&1
    case "$options" in *e*) set -e ;; esac
    case "$options" in *u*) set -u ;; esac
    active="$(node --version 2>/dev/null || true)"
  fi

  if [ -z "$active" ]; then
    echo "toolchain: node is not installed; .nvmrc pins $pinned (nvm install $pinned)" >&2
    return 1
  fi
  active="${active#v}"
  if [[ "$active." != "$pinned".* ]]; then
    echo "toolchain: node $active is active but .nvmrc pins $pinned; install it with: nvm install $pinned" >&2
    return 1
  fi
  export TOOLCHAIN_VERSION="$active"

  manager="$(jq -r '.packageManager // ""' "$root/package.json" 2>/dev/null || true)"
  [ -n "$manager" ] || manager="$(jq -r '.packageManager // ""' "$home/package.json" 2>/dev/null || true)"
  name="${manager%%@*}"
  version="${manager#*@}"
  version="${version%%+*}"
  if [ "$name" != npm ] || [ "$version" = "$manager" ]; then
    echo "toolchain: package.json pins ${manager:-no packageManager}; pin npm with: npm pkg set packageManager=npm@\$(npm --version)" >&2
    return 1
  fi
  if ! current="$(pm_version npm)"; then
    echo "toolchain: npm is not installed; package.json pins npm@$version" >&2
    return 1
  fi
  if [ "$current" != "$version" ]; then
    echo "toolchain: npm $current is active but package.json pins $version; install it with: npm install -g npm@$version" >&2
    return 1
  fi
}

audit_packages() {
  npm audit --audit-level=moderate --fetch-timeout=20000 --fetch-retries=0
}

packages_check() {
  local root="$1" home
  [ "${FLOW_CHECKED_APP:-}" != "$root" ] || return 0
  home="$(packages_home npm "$root")"
  export FLOW_PACKAGES_HOME="$home"
  if [ ! -d "$home/node_modules" ]; then
    echo "packages: node_modules is missing; run bin/dependencies" >&2
    return 1
  fi
  if ! (cd "$root" && npm ls --depth=0 >/dev/null 2>&1); then
    echo "packages: node_modules does not match package.json; run bin/dependencies" >&2
    return 1
  fi
  if [ ! -f "$home/package-lock.json" ]; then
    echo "packages: package-lock.json is missing; run bin/dependencies" >&2
    return 1
  fi
  if ! jq -e -n --slurpfile want "$home/package-lock.json" --slurpfile have "$home/node_modules/.package-lock.json" '
    ($have[0].packages // {}) as $h
    | all($want[0].packages // {} | to_entries[] | select(.key | split("/") | index("node_modules"));
      ($h[.key] | {version, resolved, integrity}) == (.value | {version, resolved, integrity})
      or (.value.optional and $h[.key] == null))' >/dev/null 2>&1; then
    echo "packages: node_modules does not match package-lock.json; run bin/dependencies" >&2
    return 1
  fi
}
