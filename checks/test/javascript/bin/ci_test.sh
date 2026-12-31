#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load ci_plants node_gate same_checks smoke

language_sections javascript smoke same_checks ci_plants node_warnings
