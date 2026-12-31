#!/usr/bin/env bash

# shellcheck source=app.sh
. "${BASH_SOURCE[0]%/*}/app.sh"

KEPT=""
MANIFESTS=()

put_back() {
  local at
  [ -n "$KEPT" ] || return 0
  for at in ${MANIFESTS[@]+"${!MANIFESTS[@]}"}; do
    cp "$KEPT/$at/${MANIFESTS[$at]##*/}" "${MANIFESTS[$at]}"
  done
  if [ -f "$KEPT/lock" ]; then
    cp "$KEPT/lock" "$LOCK"
  else
    rm -f "$LOCK"
  fi
  KEPT=""
}

edit_ranges() {
  local at
  for at in ${MANIFESTS[@]+"${!MANIFESTS[@]}"}; do
    change_ranges "$KEPT/$at/${MANIFESTS[$at]##*/}" "$@" >"$KEPT/new" || return 1
    cp "$KEPT/new" "${MANIFESTS[$at]}"
  done
}

unchanged() {
  local at
  for at in ${MANIFESTS[@]+"${!MANIFESTS[@]}"}; do
    cmp -s "$KEPT/$at/${MANIFESTS[$at]##*/}" "${MANIFESTS[$at]}" || return 1
  done
}

newest() {
  local files="$2" file
  LOCK="$1"
  shift 2
  KEPT="$(tmp_dir)"
  trap 'put_back; rm -rf "$tmp"' EXIT
  [ ! -f "$LOCK" ] || cp "$LOCK" "$KEPT/lock"
  while IFS= read -r file; do
    [ -f "$file" ] || continue
    mkdir "$KEPT/${#MANIFESTS[@]}"
    cp "$file" "$KEPT/${#MANIFESTS[@]}/"
    MANIFESTS+=("$file")
  done <<<"$files"
  if edit_ranges && "$@" && { unchanged || { edit_ranges "$LOCK" && "$@"; }; }; then
    KEPT=""
    return 0
  fi
  put_back
  echo "bin/dependencies: the newest versions do not install together (above), so ${MANIFESTS[0]##*/} is as it was;" \
    "hold a package back with a file in checks/ that has a pins=<name> line" >&2
  return 1
}
