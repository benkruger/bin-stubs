#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load changed_plants same_checks smoke unsafe

language_sections python smoke same_checks changed_plants unsafe
