#!/usr/bin/env bash

is_ungated() {
  case "${1##*/}" in
    *.md | .apps | .gitignore | .gitattributes | .nvmrc | .ci-timeout | .ci-knobs | .editorconfig) return 0 ;;
    *) return 1 ;;
  esac
}

is_bash_script() {
  local first="" shebang='^#!(.*[^[:alnum:]_])?bash([^[:alnum:]_]|$)'
  case "$1" in
    *.sh | *.bash) return 0 ;;
  esac
  IFS= read -r first <"$1" || true
  [[ "$first" =~ $shebang ]]
}

is_data() {
  case "$1" in
    public/*.json | public/*.jsonc | public/*.css) return 0 ;;
    e2e/fixtures/*.json | e2e/fixtures/*.jsonc | e2e/fixtures/*.css) return 0 ;;
    *.js | *.mjs | *.cjs | *.jsx | *.ts | *.tsx | *.mts | *.cts | *.css | *.json | *.jsonc | *.json5) return 1 ;;
    public/* | e2e/fixtures/* | .husky/*) return 0 ;;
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

marked_files() {
  git ls-files --cached --others --exclude-standard | git check-attr --stdin "$1" | sed -nE "s/: $1: (set|true)\$//p"
}

only_authored() {
  local path kept=() vendored
  vendored=$'\n'"$(marked_files linguist-vendored | awk '/^(public|e2e\/fixtures)\//')"$'\n'
  for path in ${FILES[@]+"${FILES[@]}"}; do
    if [ "${path##*/}" != package-lock.json ] && ! is_data "$path" && [[ "$vendored" != *$'\n'"$path"$'\n'* ]]; then
      kept+=("$path")
    fi
  done
  FILES=(${kept[@]+"${kept[@]}"})
}
