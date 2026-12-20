#!/usr/bin/env bash

[ -z "${_TMP_SCOPE:-}" ] || return 0

TMP_LINK=/tmp
TMP_ROOT="$TMP_LINK"
[ ! -L "$TMP_LINK" ] || [ ! -d /private/tmp ] || TMP_ROOT=/private/tmp
_TMP_LIB="${BASH_SOURCE[0]%/*}"
[ "$_TMP_LIB" != "${BASH_SOURCE[0]}" ] || _TMP_LIB=.
_TMP_OWN=""
_TMP_OWN_HOME=""
_TMP_EXIT=()

_tmp_refuse() {
  echo "bin/lib/tmp.sh: $*" >&2
  exit 1
}

_tmp_name() {
  local name="$1" plain='^[A-Za-z0-9_][A-Za-z0-9._-]*$' sum
  if [[ "$name" =~ $plain ]] && [ "${#name}" -le 40 ] && [ "$name" != main ]; then
    printf '%s\n' "$name"
    return 0
  fi
  sum="$(printf '%s' "$name" | cksum)"
  name="${name//[^A-Za-z0-9._-]/_}"
  printf 'x%.24s-%08x\n' "$name" "${sum%% *}"
}

tmp_home() {
  local at="${1:-$_TMP_LIB/../..}" out common gitdir top branch=main sum
  if out="$(git -C "$at" rev-parse --path-format=absolute --git-common-dir --git-dir --show-toplevel 2>/dev/null)"; then
    {
      IFS= read -r common
      IFS= read -r gitdir
      IFS= read -r top
    } <<<"$out"
    [ "$gitdir" = "$common" ] || branch="$(_tmp_name "${top##*/}")"
    [ "${common##*/}" != .git ] || common="${common%/.git}"
  else
    common="$(cd "$at" && pwd -P)"
  fi
  sum="$(printf '%s:%s' "$UID" "$common" | cksum)"
  printf '%s/%s-%08x/%s\n' "$TMP_ROOT" "$(_tmp_name "${common##*/}")" "${sum%% *}" "$branch"
}

_tmp_live() {
  [ -n "${BIN_TMP_HOME:-}" ] && [ -n "${BIN_TMP_RUN:-}" ] && [ -n "${BIN_TMP_OWNER:-}" ] || return 1
  case "$BIN_TMP_OWNER" in
    *[!0-9]*) return 1 ;;
  esac
  case "$BIN_TMP_RUN:$BIN_TMP_HOME" in
    "$TMP_ROOT"/*:"$TMP_ROOT"/*) ;;
    *) return 1 ;;
  esac
  [ -d "$BIN_TMP_RUN" ] && [ ! -L "$BIN_TMP_RUN" ] && [ -O "$BIN_TMP_RUN" ] || return 1
  kill -0 "$BIN_TMP_OWNER" 2>/dev/null
}

_tmp_open() {
  local home="$1" base="${1%/*}" tries=0
  while :; do
    if [ -e "$base" ] || [ -L "$base" ]; then
      [ -d "$base" ] && [ ! -L "$base" ] && [ -O "$base" ] || _tmp_refuse "$base is not a folder this user owns"
    fi
    (umask 077 && mkdir -p "$home/$$/$$") 2>/dev/null || true
    if [ -d "$home/$$/$$" ] && [ ! -L "$base" ] && [ -O "$base" ]; then
      return 0
    fi
    tries=$((tries + 1))
    [ "$tries" -lt 5 ] || _tmp_refuse "could not make $home/$$"
  done
}

_tmp_sweep() {
  local home="$1" dir
  for dir in "$home"/[0-9]*; do
    [ -d "$dir" ] || continue
    case "${dir##*/}" in
      *[!0-9]*) continue ;;
    esac
    kill -0 "${dir##*/}" 2>/dev/null || rm -rf "$dir"
  done
  [ ! -d "$home/kept" ] || find "$home/kept" -mindepth 1 -maxdepth 1 -mtime +7 -exec rm -rf {} +
}

_tmp_exit() {
  local i
  for ((i = ${#_TMP_EXIT[@]} - 1; i >= 0; i--)); do
    eval "${_TMP_EXIT[$i]}" || true
  done
  [ ! -d "$_TMP_SCOPE" ] || rm -rf "$_TMP_SCOPE"
  [ -n "$_TMP_OWN" ] || return 0
  rm -rf "$_TMP_OWN"
  [ -z "$_TMP_OWN_HOME" ] ||
    rmdir "$_TMP_OWN_HOME/kept" "$_TMP_OWN_HOME" "${_TMP_OWN_HOME%/*}" 2>/dev/null || true
}

_tmp_start() {
  local home
  if ! _tmp_live || [ ! -w "$BIN_TMP_RUN" ]; then
    home="$(tmp_home)"
    _tmp_open "$home"
    _tmp_sweep "$home"
    BIN_TMP_HOME="$home"
    BIN_TMP_RUN="$home/$$"
    BIN_TMP_OWNER="$$"
    export BIN_TMP_HOME BIN_TMP_RUN BIN_TMP_OWNER
  fi
  if [ "$BIN_TMP_OWNER" = "$$" ]; then
    _TMP_OWN="$BIN_TMP_RUN"
    [ "${BIN_TMP_RUN%/*}" != "$BIN_TMP_HOME" ] || _TMP_OWN_HOME="$BIN_TMP_HOME"
  fi
  _TMP_SCOPE="$BIN_TMP_RUN/$$"
  export TMPDIR="$BIN_TMP_RUN"
  trap _tmp_exit EXIT
}

tmp_file() {
  [ -d "$_TMP_SCOPE" ] || mkdir -p "$_TMP_SCOPE"
  mktemp "$_TMP_SCOPE/${1:-tmp}.XXXXXX"
}

tmp_dir() {
  [ -d "$_TMP_SCOPE" ] || mkdir -p "$_TMP_SCOPE"
  mktemp -d "$_TMP_SCOPE/${1:-tmp}.XXXXXX"
}

tmp_keep() {
  local tries=0
  while :; do
    (umask 077 && mkdir -p "$BIN_TMP_HOME/kept") 2>/dev/null || true
    if mktemp -d "$BIN_TMP_HOME/kept/${1:-kept}.XXXXXX" 2>/dev/null; then return 0; fi
    tries=$((tries + 1))
    [ "$tries" -lt 5 ] || _tmp_refuse "could not make a folder in $BIN_TMP_HOME/kept"
  done
}

tmp_on_exit() { _TMP_EXIT+=("$1"); }

tmp_nest() {
  mkdir -p "$1" "$2"
  BIN_TMP_RUN="$1"
  BIN_TMP_HOME="$2"
  BIN_TMP_OWNER="$$"
  export BIN_TMP_HOME BIN_TMP_RUN BIN_TMP_OWNER TMPDIR="$1"
}

_tmp_started() {
  ps -A -o pid=,ppid=,pgid= 2>/dev/null | awk -v me="$$" '
    { parent[$1] = $2; group[$1] = $3; order[NR] = $1 }
    END {
      for (i = 1; i <= NR; i++) {
        pid = order[i]
        at = pid
        for (depth = 0; depth < 64 && at != "" && at > 1 && at != me; depth++) at = parent[at]
        if (at != me || pid == me) continue
        print pid
        if (group[pid] == pid) print "-" pid
      }
    }'
}

tmp_stop() {
  local grace="$(($1 * 10))" target targets=() left tries=0
  while IFS= read -r target; do
    [ -z "$target" ] || targets+=("$target")
  done <<<"$(_tmp_started)"
  for target in ${targets[@]+"${targets[@]}"}; do
    kill -TERM -- "$target" 2>/dev/null || true
  done
  while :; do
    left=0
    for target in ${targets[@]+"${targets[@]}"}; do
      kill -0 -- "$target" 2>/dev/null || continue
      left=1
      [ "$tries" -ne "$grace" ] || kill -KILL -- "$target" 2>/dev/null || true
    done
    [ "$left" -eq 1 ] && [ "$tries" -lt "$((grace + 20))" ] || return 0
    tries=$((tries + 1))
    sleep 0.1
  done
}

_tmp_remove() {
  local rest="${1#"$TMP_ROOT"/}"
  case "$rest" in
    "$1" | */*/* | */. | */..) _tmp_refuse "refused to delete $1" ;;
    ?*-????????/?*) ;;
    *) _tmp_refuse "refused to delete $1" ;;
  esac
  rm -rf "$1"
}

tmp_wipe() {
  local home
  home="$(tmp_home "$@")"
  _tmp_remove "$home"
  rmdir "${home%/*}" 2>/dev/null || true
}

tmp_drop() {
  local home base list path kept=() name dir
  home="$(tmp_home)"
  base="${home%/*}"
  list="$(git -C "$_TMP_LIB" worktree list --porcelain 2>/dev/null)" || return 0
  while IFS= read -r path; do
    case "$path" in
      "worktree "*) kept+=("$(tmp_home "${path#worktree }")") ;;
    esac
  done <<<"$list"
  [ "${#kept[@]}" -gt 0 ] || return 0
  for dir in "$base"/*; do
    [ -d "$dir" ] || continue
    for name in "${kept[@]}"; do
      [ "$name" != "$dir" ] || continue 2
    done
    _tmp_remove "$dir"
  done
  rmdir "$base" 2>/dev/null || true
}

_tmp_start
