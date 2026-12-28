#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load changed_plants ci_plants same_checks smoke unsafe

language_sections rails smoke same_checks ci_plants changed_plants unsafe
