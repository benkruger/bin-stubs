#!/usr/bin/env bash

held_packages() {
  local top check
  top="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  for check in "$top"/checks/*; do
    [ ! -f "$check" ] || sed -n 's/^pins=//p' "$check"
  done
}

newest_failed() {
  echo "bin/dependencies: the newest versions do not install together (above), so $1 is as it was;" \
    "hold a package back with a file in checks/ that has a pins=<name> line" >&2
}

npm_members() {
  jq -e 'has("workspaces")' package.json >/dev/null
}

npm_ranges() {
  local kinds=(dependencies devDependencies optionalDependencies)
  {
    npm pkg get "${kinds[@]}" --json | jq '{"-": .}'
    ! npm_members || npm pkg get "${kinds[@]}" --json --workspaces
  } | jq -rs --arg held "$(held_packages)" '
    add // {} | keys as $members
    | to_entries[] | .key as $app
    | .value | to_entries[] | .key as $kind
    | .value | to_entries[] | select(.value | test("^[v=^~<>]* *[0-9]"))
    | select(.key | IN($members[], ($held | split("\n")[])) | not)
    | [$app, $kind, .key, .value] | @tsv'
}

npm_latest() {
  cut -f 3 <<<"$1" | sort -u | xargs -P 8 -I '{}' bash -c \
    'version="$(npm view "$1" version)" && [ -n "$version" ] && printf "%s\t%s\n" "$1" "$version"' _ '{}'
}

npm_moves() {
  jq -nr --rawfile latest <(printf '%s' "$2") --arg ranges "$1" '
    def rows: split("\n") | map(select(. != "") | split("\t"));
    def parts: capture("(?<v>[0-9]+([.][0-9]+)*)").v | split(".") | map(tonumber);
    def meets($to): parts as $from
      | if test("<| - |^ *[v=]*[0-9]+[.][0-9]+[.][0-9]") then false
        elif test("^ *>") then true
        elif test("^ *\\^") then ([range($from | length) | select($from[.] > 0)][0] // ($from | length - 1)) as $at
          | $from[:$at + 1] == $to[:$at + 1]
        elif test("^ *~") then $from[:2] == $to[:$from[:2] | length]
        else $from == $to[:$from | length] end;
    ($latest | rows | map({ key: .[0], value: .[1] }) | from_entries) as $latest
    | $ranges | rows[]
    | $latest[.[2]] as $new | ($new | parts) as $to
    | (.[3] | split("||")) as $any
    | select(all($any[]; meets($to) | not) and $to >= ($any[-1] | parts))
    | [.[0], .[1], .[2], "^" + $new] | @tsv'
}

npm_set() {
  local app kind name to where
  while IFS=$'\t' read -r app kind name to; do
    where=()
    [ "$app" = - ] || where=(--workspace "$app")
    npm pkg set "${kind}[$name]=$to" ${where[@]+"${where[@]}"} || return 1
  done <<<"$1"
}

npm_newest() {
  local ranges latest moves=""
  ranges="$(npm_ranges)" || return 1
  if [ -n "$ranges" ]; then
    latest="$(npm_latest "$ranges")" || return 1
    moves="$(npm_moves "$ranges" "$latest")" || return 1
  fi
  if [ -z "$moves" ]; then
    "$@"
    return
  fi
  newest_keep "$(
    printf '%s\n' package.json package-lock.json
    git -c core.quotePath=false ls-files --cached --others --exclude-standard -- '*/package.json' 2>/dev/null
  )"
  if npm_set "$moves" && "$@"; then
    NEWEST_KEPT=""
    return 0
  fi
  newest_put_back
  newest_failed package.json
  return 1
}

range_edits() {
  HELD="$(held_packages)" perl "${BASH_SOURCE[0]%/*}/ranges.pl" "$@"
}

gem_ranges() {
  HELD="$(held_packages)" ruby -W0 -rbundler -rripper - "$@" <<'RB'
mode, file, lock = ARGV
held = ENV.fetch("HELD").split("\n")
source = File.binread(file)
starts = source.lines.each_with_object([0]) { |line, at| at << (at.last + line.bytesize) }
tokens = Ripper.lex(source).map { |(line, column), type, text| [starts[line - 1] + column, type, text] }
gems = tokens.each_index.filter_map do |i|
  next unless tokens[i][1] == :on_ident && tokens[i][2] == "gem"

  rest = tokens[(i + 1)..].reject { |token| %i[on_sp on_ignored_nl on_lparen].include?(token[1]) }
  strings = []
  while rest[0]&.at(1) == :on_tstring_beg && rest[1][1] == :on_tstring_content && rest[2][1] == :on_tstring_end
    strings << [rest[1][2], rest[0][2], rest[2][0] + 1]
    break unless rest[3][1] == :on_comma

    rest = rest.drop(4)
  end
  next if strings.length < 2

  ranges = strings.drop(1).map(&:first)
  { name: strings[0][0], ranges:, quote: strings[0][1], from: strings[0][2], to: strings[-1][2] }
end
if mode == "holds"
  gems.each do |gem|
    puts [gem[:name], gem[:ranges].join(", ")].join("\t") if gem[:ranges].any? { |range| range.match?(/\A\s*[\d=<]/) }
  end
  exit
end
gems.reject! do |gem|
  held.include?(gem[:name]) || gem[:ranges].all? { |range| range.match?(/\A\s*(>|!)/) || range.match?(/[a-z]/i) }
end
versions = lock ? Bundler::LockfileParser.new(File.read(lock)).specs.to_h { |spec| [spec.name, spec.version] } : {}
gems.reverse_each do |gem|
  version = versions[gem[:name]]
  pinned = gem[:ranges].any? { |range| range.match?(/\A\s*[\d=<]/) }
  next if lock && (!version || (!pinned && Gem::Requirement.new(gem[:ranges]).satisfied_by?(version)))

  text = version ? ", #{gem[:quote]}~> #{version}#{gem[:quote]}" : ""
  source.bytesplice(gem[:from], gem[:to] - gem[:from], text)
end
print source
RB
}

NEWEST_KEPT=""
NEWEST_FILES=()

newest_keep() {
  local file at
  NEWEST_KEPT="$(tmp_dir newest)"
  NEWEST_FILES=()
  while IFS= read -r file; do
    at="${#NEWEST_FILES[@]}"
    NEWEST_FILES+=("$file")
    mkdir "$NEWEST_KEPT/$at"
    [ ! -f "$file" ] || cp "$file" "$NEWEST_KEPT/$at/"
  done <<<"$1"
  tmp_on_exit newest_put_back
}

newest_put_back() {
  local at file
  [ -n "$NEWEST_KEPT" ] || return 0
  for at in "${!NEWEST_FILES[@]}"; do
    file="${NEWEST_FILES[$at]}"
    if [ -f "$NEWEST_KEPT/$at/${file##*/}" ]; then
      cp "$NEWEST_KEPT/$at/${file##*/}" "$file"
    else
      rm -f "$file"
    fi
  done
  NEWEST_KEPT=""
}

newest_edit() {
  local edits="$1" mode="$2" lock="$3" at file from=()
  for at in "${!NEWEST_FILES[@]}"; do
    file="${NEWEST_FILES[$at]}"
    [ "$file" != "$lock" ] || continue
    from=("$NEWEST_KEPT/$at/${file##*/}")
    [ "$mode" = loosen ] || from+=("$lock")
    "$edits" "$mode" "${from[@]}" >"$NEWEST_KEPT/$at.new" || return 1
    cp "$NEWEST_KEPT/$at.new" "$file"
  done
}

newest() {
  local edits="$1" lock="$2" files="$3" file found="" changed=0
  shift 3
  while IFS= read -r file; do
    [ -f "$file" ] || continue
    found+="$file"$'\n'
    "$edits" loosen "$file" | cmp -s - "$file" || changed=1
  done <<<"$files"
  if [ "$changed" -eq 0 ]; then
    "$@"
    return
  fi
  newest_keep "$found$lock"
  if newest_edit "$edits" loosen "$lock" && "$@" && newest_edit "$edits" set "$lock" && "$@"; then
    NEWEST_KEPT=""
    return 0
  fi
  file="${NEWEST_FILES[0]##*/}"
  newest_put_back
  newest_failed "$file"
  return 1
}
