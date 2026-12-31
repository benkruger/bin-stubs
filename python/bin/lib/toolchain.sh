#!/usr/bin/env bash

export PATH="${PATH}:${HOME}/.local/bin"
export UV_PYTHON_DOWNLOADS=never
unset PYTEST_ADDOPTS

toolchain_check() {
  local root="$1" pinned found
  if [ ! -f "$root/.python-version" ]; then
    echo "toolchain: .python-version is missing; pin Python with: uv python pin <version>" >&2
    return 1
  fi
  pinned="$(tr -d '[:space:]' <"$root/.python-version")"
  if ! found="$(cd "$root" && uv python find 2>/dev/null)"; then
    echo "toolchain: no installed Python matches .python-version ($pinned); install it with: uv python install $pinned" >&2
    return 1
  fi
  TOOLCHAIN_VERSION="$("$found" --version)"
  export TOOLCHAIN_VERSION
}
