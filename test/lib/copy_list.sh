#!/usr/bin/env bash

copy_list_guard() {
  run_log "$1/tests/guards"
  grep -E "prime this repo again|tests/copy-list" "${LAST_LOG}" || true
}
