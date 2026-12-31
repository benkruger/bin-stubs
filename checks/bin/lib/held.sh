#!/usr/bin/env bash

gem_holds() {
  ruby -W0 -rripper - "$1" <<'RB'
tokens = Ripper.lex(File.read(ARGV[0])).reject { |token| %i[on_sp on_ignored_nl on_lparen].include?(token[1]) }
tokens.each_index do |i|
  next unless tokens[i][1] == :on_ident && tokens[i][2] == "gem"

  rest = tokens[(i + 1)..]
  strings = []
  while rest[0]&.at(1) == :on_tstring_beg && rest[1][1] == :on_tstring_content && rest[2][1] == :on_tstring_end
    strings << rest[1][2]
    break unless rest[3][1] == :on_comma

    rest = rest.drop(4)
  end
  name, *ranges = strings
  puts [name, ranges.join(", ")].join("\t") if ranges.any? { |range| range.match?(/\A\s*[\d=<]/) }
end
RB
}

held_ranges() {
  case "/$1" in
    */package.json)
      jq -r '[.dependencies, .devDependencies, .optionalDependencies, .overrides] | map(objects | to_entries[])[]
        | select((.value | type) == "string")
        | select(.value | test("^[v=]*[0-9]+[.][0-9]+[.][0-9]+|<| - "))
        | [.key, .value] | @tsv' "$1"
      ;;
    */Gemfile) gem_holds "$1" ;;
    */pyproject.toml | */Cargo.toml | */Package.swift | */project.pbxproj) perl "$LIB/held.pl" "$1" ;;
  esac
}

held_back() {
  local path name range known
  known=$'\n'"$(grep -hs '^pins=' checks/* | cut -d = -f 2- || true)"$'\n'
  for path in "$@"; do
    while IFS=$'\t' read -r name range; do
      [[ "$known" != *$'\n'"$name"$'\n'* ]] || continue
      echo "$path: holds $name at $range; say why in a file in checks/ with the line pins=$name, or let bin/dependencies move it"
    done < <(held_ranges "$path")
  done
}
