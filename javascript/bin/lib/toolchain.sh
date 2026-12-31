#!/usr/bin/env bash

export NODE_DISABLE_COMPILE_CACHE=1
unset NO_COLOR NODE_DISABLE_COLORS NODE_NO_WARNINGS
unset npm_config_loglevel NPM_CONFIG_LOGLEVEL npm_config_node_options NPM_CONFIG_NODE_OPTIONS

toolchain_check() {
  local root="$1" pinned active nvm_script manager name version current
  if [ ! -f "$root/.nvmrc" ]; then
    echo "toolchain: .nvmrc is missing; pin Node with: node --version | sed 's/^v//' > .nvmrc" >&2
    return 1
  fi
  pinned="$(tr -d '[:space:]' <"$root/.nvmrc")"
  if ! [[ "$pinned" =~ ^v?[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "toolchain: .nvmrc holds \"$pinned\", not a version; pin Node with: node --version | sed 's/^v//' > .nvmrc" >&2
    return 1
  fi
  pinned="${pinned#v}"

  active="$(node --version 2>/dev/null || true)"
  nvm_script="${NVM_DIR:-$HOME/.nvm}/nvm.sh"
  if [[ "${active#v}." != "$pinned".* ]] && [ -s "$nvm_script" ]; then
    set +eu
    # shellcheck source=/dev/null
    . "$nvm_script"
    nvm use "$pinned" >/dev/null 2>&1
    set -eu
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

  manager="$(jq -r '.packageManager // ""' "$root/package.json")"
  name="${manager%%@*}"
  version="${manager#*@}"
  version="${version%%+*}"
  if [ "$name" != npm ]; then
    echo "toolchain: package.json pins ${manager:-no packageManager}; pin npm with: npm pkg set packageManager=npm@\$(npm --version)" >&2
    return 1
  fi
  if ! current="$(npm --version 2>/dev/null)"; then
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
  local root="$1"
  if [ ! -d "$root/node_modules" ]; then
    echo "packages: node_modules is missing; run bin/dependencies" >&2
    return 1
  fi
  if ! (cd "$root" && npm ls --depth=0 >/dev/null 2>&1); then
    echo "packages: node_modules does not match package.json; run bin/dependencies" >&2
    return 1
  fi
  if [ ! -f "$root/package-lock.json" ]; then
    echo "packages: package-lock.json is missing; run bin/dependencies" >&2
    return 1
  fi
  if ! jq -e -n --slurpfile want "$root/package-lock.json" --slurpfile have "$root/node_modules/.package-lock.json" '
    ($have[0].packages // {}) as $h
    | all($want[0].packages // {} | to_entries[] | select(.key | split("/") | index("node_modules"));
      ($h[.key] | {version, resolved, integrity}) == (.value | {version, resolved, integrity})
      or (.value.optional and $h[.key] == null))' >/dev/null 2>&1; then
    echo "packages: node_modules does not match package-lock.json; run bin/dependencies" >&2
    return 1
  fi
}
