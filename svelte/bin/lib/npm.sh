#!/usr/bin/env bash

# shellcheck source=app.sh
. "${BASH_SOURCE[0]%/*}/app.sh"

npm_ranges() {
  jq -r --arg held "${HELD:-}" '
    {dependencies, devDependencies, optionalDependencies}
    | to_entries[] | .key as $kind
    | .value // {} | to_entries[] | select(.value | test("^[v=^~<>]* *[0-9]"))
    | select(.key | IN($held | split("\n")[]) | not)
    | [$kind, .key, .value] | @tsv' package.json
}

npm_latest() {
  cut -f 2 <<<"$1" | sort -u | xargs -P 8 -I '{}' bash -c \
    'version="$(npm view "$1" version)" && printf "%s\t%s\n" "$1" "$version"' _ '{}'
}

npm_moves() {
  jq -nr --rawfile latest <(printf '%s' "$2") --arg ranges "$1" '
    def rows: split("\n") | map(select(. != "") | split("\t"));
    def parts: capture("(?<v>[0-9]+([.][0-9]+)*)").v | split(".") | map(tonumber);
    def meets($to): parts as $from
      | if test("^ *\\^") then ([range($from | length) | select($from[.] > 0)][0] // ($from | length - 1)) as $at
          | $from[:$at + 1] == $to[:$at + 1]
        elif test("^ *~") then $from[:2] == $to[:$from[:2] | length]
        else false end;
    ($latest | rows | map({ key: .[0], value: .[1] }) | from_entries) as $latest
    | $ranges | rows[]
    | $latest[.[1]] as $new | ($new | parts) as $to
    | select((.[2] | meets($to) | not) and $to >= (.[2] | parts))
    | "\(.[0])[\(.[1])]=^\($new)"'
}

npm_put_back() {
  cp "$tmp/package.json" package.json
  if [ -f "$tmp/package-lock.json" ]; then
    cp "$tmp/package-lock.json" package-lock.json
  else
    rm -f package-lock.json
  fi
}

npm_newest() {
  local ranges latest listing move moves=()
  ranges="$(npm_ranges)"
  if [ -n "$ranges" ]; then
    latest="$(npm_latest "$ranges")"
    listing="$(npm_moves "$ranges" "$latest")"
    while IFS= read -r move; do
      [ -z "$move" ] || moves+=("$move")
    done <<<"$listing"
  fi
  if [ "${#moves[@]}" -eq 0 ]; then
    "$@"
    return
  fi
  cp package.json "$tmp/"
  [ ! -f package-lock.json ] || cp package-lock.json "$tmp/"
  trap 'npm_put_back; rm -rf "$tmp"' EXIT
  if npm pkg set "${moves[@]}" && "$@"; then
    trap 'rm -rf "$tmp"' EXIT
    return 0
  fi
  echo "bin/dependencies: the newest versions do not install together (above), so package.json is as it was;" \
    "hold a package back with a file in checks/ that has a pins=<name> line" >&2
  return 1
}
