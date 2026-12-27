#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
language_sections javascript smoke same_checks ci_plants node_warnings
