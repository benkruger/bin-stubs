#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases seeds

section_coverage() {
  local app
  committed_app
  coverage_gap "$app" "$lang"
}

language_sections svelte coverage strays
