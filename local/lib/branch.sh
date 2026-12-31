#!/usr/bin/env bash

refuse() {
  echo "${0##*/}: $*" >&2
  exit 1
}

enter_main() {
  local common
  common="$(git rev-parse --path-format=absolute --git-common-dir)" || exit 1
  cd "${common%/.git}" || exit 1
}

check_branch() {
  [[ "$1" != */* ]] || refuse "unsafe branch name: '$1'; it cannot hold a slash"
  git check-ref-format --branch "$1" >/dev/null 2>&1 || refuse "unsafe branch name: '$1'"
}

pull_upstream() {
  git rev-parse -q --verify '@{upstream}' >/dev/null 2>&1 || return 1
  git pull -q --ff-only || exit
}
