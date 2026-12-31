#!/usr/bin/env bash

export LANGUAGES=(typescript svelte javascript python rails rust ios shell)
LISTED="$WORK/listed"
"$SHIPPED/bin/copy-list" >"$LISTED"
REPO_ATTRIBUTES="$("$SHIPPED/bin/copy-list" --attributes)"
REPO_IGNORE="$("$SHIPPED/bin/copy-list" --ignore)"
REPO_IGNORE+=$'\nvendor/\n.bundle/'
export REPO_ATTRIBUTES REPO_IGNORE

listed() {
  local wanted="$1" langs=" every ${*:2} " sum mode group target source
  IFS= read -r sum
  printf '%s\n' "$sum"
  while IFS=$'\t' read -r sum mode group target source; do
    [[ "$target" =~ $wanted ]] || continue
    [ "$#" -eq 1 ] || [[ "$langs" == *" $group "* ]] || continue
    printf '%s\t%s\t%s\t%s\t%s\n' "$sum" "$mode" "$group" "$target" "$source"
  done
}

copy_files() {
  local repo="$1" list="$2" target source dir at="" batch=()
  while IFS=$'\t' read -r _ _ _ target source; do
    [ -n "$source" ] || continue
    dir="."
    [ "$target" = "${target%/*}" ] || dir="${target%/*}"
    if [ "$dir" != "$at" ]; then
      [ "${#batch[@]}" -eq 0 ] || cp "${batch[@]}" "$repo/$at/"
      mkdir -p "$repo/$dir"
      at="$dir"
      batch=()
    fi
    batch+=("$SHIPPED/$source")
  done <"$list"
  [ "${#batch[@]}" -eq 0 ] || cp "${batch[@]}" "$repo/$at/"
}

copy_listed() {
  local repo="$1"
  shift
  mkdir -p "$repo/checks"
  listed "$@" <"$LISTED" >"$repo/checks/copy-list"
  copy_files "$repo" "$repo/checks/copy-list"
}

copy_bin() { copy_files "$1" <(listed '^bin/' <"$LISTED"); }

prime_settings() { "$SHIPPED/bin/copy-list" --settings "$@"; }

prime_repo() {
  local repo="$1"
  shift
  printf '# Project\n' >"$repo/CLAUDE.md"
  printf '%s\n' shell typescript svelte python ruby rust swift >"$repo/.languages"
  printf 'checks\n' >>"$repo/.apps"
  copy_listed "$repo" . "$@"
  prime_settings "$@" >"$repo/.claude/settings.json"
  "$SHIPPED/bin/copy-list" --attributes "$@" >"$repo/.gitattributes"
}

stub_suite() {
  rm -rf "$1/checks/bin"
  saying "$1/checks/bin/ci" 'set -euo pipefail' 'echo "checks passed"'
  saying "$1/checks/bin/guards" 'OUTPUT_DIRS=(node_modules dist .venv)'
  printf 'checks\n' >>"$1/.apps"
}

shell_app() {
  saying "$1/test/run" "echo \"ran ${1##*/} with: \$*\""
  add_app "$1" shell
}

shipped_shellcheck() {
  local real
  real="$(command -v shellcheck)"
  mkdir -p "$WORK/shellcheck"
  cat >"$WORK/shellcheck/shellcheck" <<STUB
#!/usr/bin/env bash
real="$real" shipped="$SHIPPED"
STUB
  cat >>"$WORK/shellcheck/shellcheck" <<'STUB'
rcs=("$HOME/.shellcheckrc" "${XDG_CONFIG_HOME:-$HOME/.config}/shellcheckrc")
for path in "$@"; do
  [[ "$path" == /* ]] || path="$PWD/$path"
  while [ -n "$path" ]; do
    path="${path%/*}"
    rcs+=("$path/.shellcheckrc" "$path/shellcheckrc")
  done
done
for path in "${rcs[@]}"; do
  [ ! -f "$path" ] || exec "$real" "$@"
done
args=() dropped=0 left=0
as_shipped() {
  local rest="/$1" twin
  while [[ "$rest" == */* ]]; do
    rest="${rest#*/}"
    for twin in "$shipped/$rest" "$shipped"/*/bin/"$rest"; do
      [ ! -f "$twin" ] || ! cmp -s "$1" "$twin" || return 0
    done
  done
  return 1
}
for path in "$@"; do
  if [ ! -f "$path" ]; then
    args+=("$path")
  elif as_shipped "$path"; then
    dropped=1
  else
    args+=("$path")
    left=1
  fi
done
[ "$dropped" -eq 0 ] || [ "$left" -eq 1 ] || exit 0
exec "$real" "${args[@]}"
STUB
  chmod +x "$WORK/shellcheck/shellcheck"
  PATH="$WORK/shellcheck:$PATH"
}

shipped_shellcheck
