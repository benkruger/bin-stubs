#!/usr/bin/env bash

copy_list_guard() {
  run_log "$1/checks/bin/guards"
  grep -E "prime this repo again|checks/copy-list" "${LAST_LOG}" || true
}
