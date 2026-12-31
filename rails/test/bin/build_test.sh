#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

section_build_plants() {
  local app
  committed_app
  ruby_file "$app/app/models/misnamed.rb" 'class Wrong' 'end'
  expect_fail leaf build
  said "misnamed.rb to define constant Misnamed" "build let a file Zeitwerk cannot load through"
  rm "$app/app/models/misnamed.rb"
  interrupted build
}

run_sections build_plants
