#!/usr/bin/env bash

# shellcheck source=../../bin/lib/newest.sh
. "$ROOT/bin/lib/newest.sh"

held_ranges() {
  case "/$1" in
    */package.json)
      jq -r '[.dependencies, .devDependencies, .optionalDependencies, .overrides] | map(objects | to_entries[])[]
        | select((.value | type) == "string")
        | select(.value | test("^[v=]*[0-9]+[.][0-9]+[.][0-9]+|<| - "))
        | [.key, .value] | @tsv' "$1"
      ;;
    */Gemfile) gem_ranges holds "$1" ;;
    */pyproject.toml | */Cargo.toml | */Package.swift | */project.pbxproj) range_edits holds "$1" ;;
  esac
}

held_back() {
  local path name range own=$'\n'
  for path in "$@"; do
    case "/$path" in
      */package.json) own+="$(jq -r '.name // empty' "$path")"$'\n' ;;
    esac
  done
  for path in "$@"; do
    while IFS=$'\t' read -r name range; do
      [[ "$own" != *$'\n'"$name"$'\n'* ]] || continue
      ! grep -qsxF -- "pins=$name" checks/* || continue
      echo "$path: holds $name at $range; say why in a file in checks/ with the line pins=$name, or let bin/dependencies move it"
    done < <(held_ranges "$path")
  done
}
