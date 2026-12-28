#!/usr/bin/env bash

checked_once() {
  local lang="$1" app="$WORK/no-app"
  say "$lang's steps skip the toolchain and package checks its bin/ci ran"
  mkdir -p "$app"
  printf '%s\n' '.package(url: "https://example.com/dep.git", from: "1.0.0")' >"$app/Package.swift"
  (
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_$lang/lib/toolchain.sh"
    FLOW_CHECKED_APP="$app" PATH=/nonexistent toolchain_check "$app" &&
      FLOW_CHECKED_APP="$app" PATH=/nonexistent packages_check "$app"
  ) || die "$lang ran a check its bin/ci already ran"
  if (
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_$lang/lib/toolchain.sh"
    toolchain_check "$app"
  ) 2>/dev/null; then
    die "$lang skipped a toolchain check nothing ran"
  fi
  if (
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_$lang/lib/toolchain.sh"
    packages_check "$app"
  ) 2>/dev/null; then
    die "$lang skipped a package check nothing ran"
  fi
  grep -qF "export FLOW_CHECKED_APP=\"\$root\"" "$BIN_STUBS/bin/lib/gate.sh" || die "$lang ci does not pass its checks to its steps"
}
