#!/usr/bin/env bash

# shellcheck source=apps.sh
. "${BASH_SOURCE[0]%/*}/apps.sh"

leaves_tests_out() {
  local name="${2%%=*}"
  option_is "${name%%:*}" leaves-out "$1"
}

negates() {
  local lang="$1" option="$2" value="$3" word='(^|[[:space:](])not([[:space:](]|$)'
  option_is "$option" expression "$lang" && [[ "$value" =~ $word ]]
}

runner_options() {
  local lang="$1" extension="$2" arg given=() passed=()
  shift 2
  for arg in "$@"; do
    if [ "${#passed[@]}" -gt 0 ] || [ "$arg" = -- ]; then
      passed+=("$arg")
    elif [ "$arg" != --all ]; then
      given+=("$arg")
    fi
  done
  split_arguments "$lang" ${given[@]+"${given[@]}"}
  RUNNER_OPTIONS=(${SPLIT_OPTIONS[@]+"${SPLIT_OPTIONS[@]}"})
  for arg in ${SPLIT_WORDS[@]+"${SPLIT_WORDS[@]}"}; do
    if [[ "$arg" != *."$extension" ]] && [ ! -e "$arg" ]; then
      RUNNER_OPTIONS+=("$arg")
    fi
  done
  RUNNER_OPTIONS+=(${passed[@]+"${passed[@]}"})
}

refuse_left_out() {
  local lang="$1" arg option=""
  shift
  for arg in "$@"; do
    if [ -n "$option" ] && is_value "$arg"; then
      if negates "$lang" "$option" "$arg"; then
        echo "bin/test: $option \"$arg\" leaves tests out; name the test to run instead" >&2
        exit 2
      fi
      option=""
      continue
    fi
    option=""
    [[ "$arg" == -?* ]] || continue
    if leaves_tests_out "$lang" "$arg"; then
      echo "bin/test: $arg leaves tests out; name the test to run instead" >&2
      exit 2
    fi
    ! opens_value "$arg" "$lang" || option="$arg"
  done
}
