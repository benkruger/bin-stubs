#!/usr/bin/env bash

# shellcheck source=apps.sh
. "${BASH_SOURCE[0]%/*}/apps.sh"

leaves_tests_out() {
  local lang="$1" name="${2%%=*}"
  case "$lang" in
    python) [[ "$name" =~ ^--(ignore|ignore-glob|deselect)$ ]] ;;
    rails) [[ "$name" == --?* ]] && [ "$(rails_long "$name")" = exclude= ] ;;
    typescript | svelte) [[ "$name" =~ ^--(exclude|shard)$ ]] ;;
    javascript) [[ "$name" =~ ^--test-(skip-pattern|shard)$ ]] ;;
    rust) [[ "$name" =~ ^--(skip|exclude|exclude-from-test)$ ]] ;;
    ios)
      [[ "${name%%:*}" =~ ^(--skip|--disable-xctest|--disable-swift-testing|-skip-testing|-skip-test-configuration)$ ]]
      ;;
  esac
}

negates() {
  local lang="$1" option="$2" value="$3" word='(^|[[:space:](])not([[:space:](]|$)'
  case "$lang" in
    python) [[ "$option" =~ ^-[a-zA-Z]*[km]$ ]] && [[ "$value" =~ $word ]] ;;
    typescript | svelte)
      case "$option" in
        --tagsFilter | --tags-filter) [[ "$value" == *!* ]] || [[ "$value" =~ $word ]] ;;
        --project) [[ "$value" == !* ]] ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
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
  OPENS_DASH=0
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
    if leaves_tests_out "$lang" "$arg" || negates "$lang" "${arg%%=*}" "${arg#*=}" ||
      negates "$lang" "${arg:0:2}" "${arg:2}"; then
      echo "bin/test: $arg leaves tests out; name the test to run instead" >&2
      exit 2
    fi
    ! opens_value "$arg" "$lang" || option="$arg"
  done
}
