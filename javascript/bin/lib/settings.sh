#!/usr/bin/env bash

setup_files() { SETUP_FILES="$(runner_setup_files)"; }

is_setup_file() {
  [[ $'\n'"${SETUP_FILES:-}"$'\n' == *$'\n'"$1"$'\n'* ]]
}

is_node_setting() {
  case "/$1" in
    */global-setup.* | */global-teardown.*) return 0 ;;
  esac
  case "$1" in
    .storybook/* | src/setupTests.* | config/*.config.js | config/*.config.[cm]js | config/*.config.ts) return 0 ;;
    src/* | lib/* | app/*) return 1 ;;
  esac
  ! is_setup_file "$1" || return 0
  case "$1" in
    */*) return 1 ;;
    .* | *.config.* | *.conf.* | *.setup.* | *.workspace.* | *.d.ts | *.d.[cm]ts) return 0 ;;
    vitest.* | vitest-* | jest.* | jest-* | setupTests.* | gulpfile.* | Gruntfile.* | plopfile.*) return 0 ;;
    webpack.* | knexfile.* | codegen.*) return 0 ;;
    *) return 1 ;;
  esac
}
