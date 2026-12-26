#!/usr/bin/env bash

# shellcheck source=../../lib/workspace.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/workspace.sh"

export PATH="${PATH}:${HOME}/.local/bin"
export UV_PYTHON_DOWNLOADS=never
unset PYTEST_ADDOPTS

toolchain_check() {
  local root="$1" pin pinned python active version
  [ "${FLOW_CHECKED_APP:-}" != "$root" ] || return 0
  pin="$root/.python-version"
  [ -f "$pin" ] || pin="$(packages_home uv "$root")/.python-version"
  if [ ! -f "$pin" ]; then
    echo "toolchain: .python-version is missing; pin Python with: uv python pin <version>" >&2
    return 1
  fi
  pinned="$(tr -d '[:space:]' <"$pin")"
  if ! python="$(cd "$root" && uv python find 2>/dev/null)"; then
    echo "toolchain: no installed Python matches .python-version ($pinned); install it with: uv python install $pinned" >&2
    return 1
  fi
  [[ "$pinned" =~ ^[^0-9\<\>=!~,]*([0-9]+(\.[0-9]+)*) ]] || return 0
  version="${BASH_REMATCH[1]}"
  active="$("$python" --version)"
  active="${active#Python }"
  case "$active" in
    "$version" | "$version".*) ;;
    *)
      echo "toolchain: Python $active is active but .python-version pins $pinned" >&2
      return 1
      ;;
  esac
}

SYNC_SCOPE=()
sync_scope() {
  local path top
  top="$(pwd -P)"
  SYNC_SCOPE=()
  while IFS= read -r path; do
    [ "$path" = "$top" ] || SYNC_SCOPE=(--all-packages --all-groups)
  done < <(uv workspace list --paths 2>/dev/null)
}

packages_match() {
  cd "$1" || return 1
  sync_scope
  uv sync ${SYNC_SCOPE[@]+"${SYNC_SCOPE[@]}"} --locked --offline --check >/dev/null 2>&1
}

packages_check() {
  local root="$1"
  [ "${FLOW_CHECKED_APP:-}" != "$root" ] || return 0
  FLOW_PACKAGES_HOME="$(packages_home uv "$root")"
  export FLOW_PACKAGES_HOME
  if ! (packages_match "$FLOW_PACKAGES_HOME"); then
    echo "packages: .venv or uv.lock does not match pyproject.toml; run bin/dependencies" >&2
    return 1
  fi
}

audit_packages() {
  UV_HTTP_TIMEOUT=20 uv audit --frozen --preview-features audit-command
}
