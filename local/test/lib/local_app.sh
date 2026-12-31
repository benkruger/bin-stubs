#!/usr/bin/env bash

local_app() {
  local repo
  repo="$(new_repo)"
  keep "$repo"
  app="$(cd "$repo" && pwd)/local"
  mkdir -p "$app/bin"
  cp "$BIN_STUBS"/local/bin/* "$app/bin/"
  cp -R "$BIN_STUBS/local/lib" "$app/lib"
  printf 'local/bin/** linguist-vendored\nlocal/lib/** linguist-vendored\n' >>"$repo/.gitattributes"
  saying "$app/commands/one" 'echo one'
  saying "$app/test/commands/one_test.sh" 'exit 0'
  saying "$app/test/run"
}
