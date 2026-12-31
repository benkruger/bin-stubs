#!/usr/bin/env bash

toolchain_check() {
  local root="$1" pinned active version
  if [ ! -f "$root/.xcode-version" ]; then
    echo "toolchain: .xcode-version is missing; pin Xcode with: xcodebuild -version | awk 'NR == 1 { print \$2 }' > .xcode-version" >&2
    return 1
  fi
  pinned="$(tr -d '[:space:]' <"$root/.xcode-version")"
  version="$(xcodebuild -version 2>/dev/null)" || version=""
  active="$(awk 'NR == 1 { print $2 }' <<<"$version")"
  if [ -z "$active" ]; then
    echo "toolchain: Xcode is not selected; .xcode-version pins $pinned (xcodes select $pinned)" >&2
    return 1
  fi
  case "$active" in
    "$pinned" | "$pinned".*) ;;
    *)
      echo "toolchain: Xcode $active is selected but .xcode-version pins $pinned; switch with: xcodes select $pinned" >&2
      return 1
      ;;
  esac
  export TOOLCHAIN_VERSION="$version"
}
