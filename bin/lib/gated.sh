#!/usr/bin/env bash

# shellcheck source=tmp.sh
. "${BASH_SOURCE[0]%/*}/tmp.sh"

is_npm_lockfile() {
  [ "${1##*/}" = package-lock.json ]
}

is_ungated() {
  case "$1" in
    *.md | tests/lib/*.pl | bin/*.pl | bin/*.txt) return 0 ;;
  esac
  case "${1##*/}" in
    .gitignore | .gitattributes | .nvmrc | .ci-timeout | .ci-knobs | .editorconfig) return 0 ;;
    *) return 1 ;;
  esac
}

is_bash_script() {
  local first="" shebang='^#!(.*[^[:alnum:]_])?bash([^[:alnum:]_]|$)'
  case "$1" in
    *.sh) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" =~ $shebang ]]
}

marked_files() {
  local attribute="$1" top prefix probe
  shift
  top="$(git rev-parse --show-toplevel)"
  prefix="$(git rev-parse --show-prefix)" || return 1
  [ -f "$top/.gitattributes" ] || return 0
  probe="$(tmp_dir bin-lib-gated-attrs)"
  git init -q "$probe" || return 1
  cp "$top/.gitattributes" "$probe/" || return 1
  printf '%s\0' "$@" | P="$prefix" perl -0pe '$_ = "$ENV{P}$_"' | git -C "$probe" check-attr -z --stdin "$attribute" |
    P="$prefix" perl -0ne 'chomp; push @f, $_; next if @f < 3; print substr($f[0], length $ENV{P}), "\n" if $f[2] =~ /^(set|true)$/; @f = ()'
}

authored_files() {
  local path kept=() served=() vendored=""
  for path in "$@"; do
    if is_npm_lockfile "$path" || is_data "$path"; then
      continue
    fi
    kept+=("$path")
    case "$path" in
      public/* | e2e/fixtures/*) served+=("$path") ;;
    esac
  done
  if [ "${#served[@]}" -gt 0 ]; then
    vendored="$(marked_files linguist-vendored "${served[@]}")" || return 1
  fi
  for path in ${kept[@]+"${kept[@]}"}; do
    [[ $'\n'"$vendored"$'\n' == *$'\n'"$path"$'\n'* ]] || printf '%s\n' "$path"
  done
}

is_data() {
  case "$1" in
    public/*.json | public/*.jsonc | public/*.css) return 0 ;;
    e2e/fixtures/*.json | e2e/fixtures/*.jsonc | e2e/fixtures/*.css) return 0 ;;
    *.js | *.mjs | *.cjs | *.jsx | *.ts | *.tsx | *.mts | *.cts | *.css | *.json | *.jsonc | *.json5) return 1 ;;
    public/* | e2e/fixtures/* | tests/copy-list | .husky/*) return 0 ;;
  esac
  case "${1##*/}" in
    LICENSE | LICENSE.txt | LICENSE-* | NOTICE | COPYING | CODEOWNERS | AUTHORS | CHANGELOG | CNAME) return 0 ;;
    robots.txt | security.txt) return 0 ;;
    Dockerfile | Dockerfile.* | *.Dockerfile | Makefile | Procfile | Caddyfile | nginx.conf | .env | .env.*) return 0 ;;
    .npmrc | .*ignore | .browserslistrc | .*-version | .tool-versions | .gitmodules | .gitkeep | .keep | .nojekyll) return 0 ;;
    *.svg | *.snap | *.sql | *.prisma | *.toml | *.csv | *.patch) return 0 ;;
  esac
  [ -s "$1" ] || return 1
  ! LC_ALL=C grep -qI '' "$1"
}
