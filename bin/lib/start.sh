#!/usr/bin/env bash

here="$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)"
root="$(cd "${APP_DIR:-$here/../..}" && pwd)"
cd "$root" || exit 1
# shellcheck source=../lib/files.sh
. "$here/../lib/files.sh"
if [ -f "$here/lib/toolchain.sh" ]; then
  # shellcheck source=/dev/null
  . "$here/lib/toolchain.sh"
fi

toolchain_ready() {
  [ -n "${CI:-}" ] || toolchain_check "$root"
}
