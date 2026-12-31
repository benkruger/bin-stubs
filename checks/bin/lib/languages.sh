#!/usr/bin/env bash

PASTED='(^|[[:space:]|;&(])(perl|ruby|python3?|node|bun|php)([[:space:]]+-[^[:space:]]+)*[[:space:]]+(-[A-Za-z0-9]*e|--eval|-)([[:space:]]|$)|(^|[[:space:]|;&(])python3?([[:space:]]+-[^[:space:]]+)*[[:space:]]+-c([[:space:]]|$)'

set_language() {
  case "$1" in
    *.sh | *.bash | *.zsh | bash | sh | zsh) language=shell ;;
    *.py | *.ipynb | python | python3) language=python ;;
    *.rb | *.rake | *.gemspec | *.jbuilder | *.ru | ruby) language=ruby ;;
    *.js | *.cjs | *.mjs | *.jsx | node) language=javascript ;;
    *.ts | *.cts | *.mts | *.tsx | bun) language=typescript ;;
    *.pl | *.pm | perl) language=perl ;;
    *.svelte) language=svelte ;;
    *.vue) language=vue ;;
    *.rs) language=rust ;;
    *.swift) language=swift ;;
    *.go) language=go ;;
    *.java) language=java ;;
    *.kt | *.kts) language=kotlin ;;
    *.php | php) language=php ;;
    *.lua) language=lua ;;
    *.c | *.h) language=c ;;
    *.cc | *.cpp | *.hpp) language=c++ ;;
    *.cs) language=c# ;;
    *.m | *.mm) language=objective-c ;;
    *.dart) language=dart ;;
    *.ex | *.exs) language=elixir ;;
    *.scala) language=scala ;;
    *.hs) language=haskell ;;
    *.jl) language=julia ;;
    *.r | *.R) language=r ;;
    *.vb) language="visual basic" ;;
    *.zig) language=zig ;;
    *) language="" ;;
  esac
}

set_shebang_language() {
  local first=""
  IFS= read -r first <"$1" || true
  [[ "$first" == '#!'* ]] || return 0
  first="${first##*/}"
  first="${first#env }"
  set_language "${first%% *}"
}

new_language() {
  [[ "$listed" != *$'\n'"$language"$'\n'* ]] || return 0
  [ "$language" != javascript ] || [[ ! "$listed" =~ $'\n'(typescript|svelte|vue)$'\n' ]] || return 0
  echo "$1: $language is not in .languages; a new language needs a plan the user approved"
}

new_languages() {
  local path language listed shipped="" line text shell_files=()
  if [ ! -f .languages ]; then
    echo ".languages is missing; list each language the repo uses, one a line"
    return 0
  fi
  listed=$'\n'"$(<.languages)"$'\n'
  [ ! -f checks/copy-list ] || shipped=$'\n'"$(cut -s -f 4 checks/copy-list)"$'\n'
  for path in "$@"; do
    [[ "$shipped" != *$'\n'"$path"$'\n'* ]] || continue
    set_language "${path##*/}"
    [[ "${path##*/}" == *.* ]] || set_shebang_language "$path"
    [ -n "$language" ] || continue
    new_language "$path"
    [ "$language" != shell ] || shell_files+=("$path")
  done
  [ "${#shell_files[@]}" -gt 0 ] || return 0
  while IFS=: read -r path line text; do
    [[ "$text" =~ $PASTED ]]
    set_language "${BASH_REMATCH[2]:-python}"
    new_language "$path:$line"
  done < <(grep_scan -nHE "$PASTED" -- "${shell_files[@]}")
}
