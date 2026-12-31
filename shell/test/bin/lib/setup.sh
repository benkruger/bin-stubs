#!/usr/bin/env bash

export HELD_ONE="bin/test: 1 passed"
export SOURCE=add TWIN=test/add_test.sh
export LINT=loose LINT_FIND=SC2086
export LINT_BODY=$'#!/usr/bin/env bash\nset -euo pipefail\necho $1'
export EXTRA=extra EXTRA_TWIN=test/extra_test.sh
export EXTRA_BODY=$'#!/usr/bin/env bash\nset -euo pipefail\necho extra'

fake_cpus() { answering "$1" getconf _NPROCESSORS_ONLN "echo $2"; }
