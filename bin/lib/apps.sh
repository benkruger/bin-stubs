#!/usr/bin/env bash

APPS_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

workspace_member() {
  local d="${1%/}" parent
  [ -f "$d/Cargo.toml" ] && [ -f "$d/../Cargo.toml" ] || return 1
  parent="$(cd "$d/.." && pwd)"
  perl -MCwd=abs_path -MFile::Glob=bsd_glob -e '
    my ($root, $name, $lib) = @ARGV;
    require "$lib/toml.pl";
    $root = abs_path($root);
    sub manifest {
      my @found = eval { toml_file("$_[0]/Cargo.toml") };
      for my $entry (@found) {
        utf8::encode($_) for $entry->{value}, @{ $entry->{path} };
      }
      return @found;
    }
    my @top = manifest($root);
    exit 1 unless grep { $_->{path}[0] eq "workspace" } @top;
    my @members = map { $_->{value} } grep { join(".", @{ $_->{path} }) eq "workspace.members.[]" } @top;
    my $matches = sub {
      my ($path, $glob) = @_;
      $glob =~ s{\A\./|/+\z}{}g;
      (my $re = quotemeta $glob) =~ s/\\\*/[^\/]*/g;
      $re =~ s/\\\?/[^\/]/g;
      return $path =~ /\A$re\z/;
    };
    exit 0 if grep { $matches->($name, $_) } @members;
    my @queue = (grep { $_->{path}[0] eq "package" } @top) ? (".") : ();
    chdir $root or exit 1;
    for my $glob (@members) {
      for my $dir (bsd_glob($glob)) {
        push @queue, $dir if -f "$dir/Cargo.toml";
      }
    }
    sub dependencies {
      my ($dir) = @_;
      return map { "$dir/$_->{value}" } grep { $_->{type} eq "string" && $_->{path}[-1] eq "path" } manifest($dir);
    }
    my %seen = map { $_ => 1 } @queue;
    while (defined(my $dir = shift @queue)) {
      for my $path (dependencies("$root/$dir")) {
        my $real = abs_path($path);
        next unless defined $real && -f "$real/Cargo.toml" && index($real, "$root/") == 0;
        my $rel = substr($real, length("$root/"));
        next if $seen{$rel}++;
        exit 0 if $rel eq $name;
        push @queue, $rel;
      }
    }
    exit 1;
  ' "$parent" "${d##*/}" "$APPS_LIB"
}

app_folders() {
  local root="$1" d name
  for d in "$root"/*/; do
    [ -d "$d" ] || continue
    name="${d%/}"
    name="${name##*/}"
    case "$name" in
      bin | tests | checks | node_modules | vendor | target) continue ;;
    esac
    ! git -C "$root" check-ignore -q "$name/" 2>/dev/null || continue
    printf '%s\n' "$name"
  done
}

is_setup_file() {
  [[ $'\n'"${SETUP_FILES:-}"$'\n' == *$'\n'"$1"$'\n'* ]]
}

in_app_folder() {
  local dir="${1%/*}"
  [ "$dir" = "${dir##*/}" ] || [ -f "${dir%/*}/package.json" ]
}

is_node_setting() {
  case "$1" in
    src/setupTests.* | */src/setupTests.* | config/*.config.js | config/*.config.[cm]js | config/*.config.ts | \
      */config/*.config.js | */config/*.config.[cm]js | */config/*.config.ts)
      ! in_app_folder "$1" || return 0
      ;;
  esac
  case "$1" in
    src/* | lib/* | app/* | */src/*) ;;
    *) ! is_setup_file "$1" || return 0 ;;
  esac
  case "$1" in
    .storybook/* | */.storybook/*) return 0 ;;
    */*) [ -f "${1%/*}/package.json" ] || return 1 ;;
  esac
  case "${1##*/}" in
    .* | *.config.* | *.conf.* | *.setup.* | *.workspace.* | *.d.ts | *.d.[cm]ts) return 0 ;;
    vitest.* | vitest-* | jest.* | jest-* | setupTests.* | gulpfile.* | Gruntfile.* | plopfile.*) return 0 ;;
    webpack.* | knexfile.* | codegen.*) return 0 ;;
    *) return 1 ;;
  esac
}

no_coverage() {
  printf '%s has no coverage row (need 100%%)\n' "$1"
}

uncovered_lines() {
  jq -r --arg real "$(pwd -P)/$2" --arg logical "$PWD/$2" '(.[$real] // .[$logical] // empty) as $file
    | [($file.s | to_entries[] | select(.value == 0) | $file.statementMap[.key].start.line),
      ($file.f | to_entries[] | select(.value == 0) | $file.fnMap[.key].loc.start.line),
      ($file.b | to_entries[] | .key as $branch | .value | to_entries[] | select(.value == 0)
        | $file.branchMap[$branch].locations[.key].start.line)]
    | unique | map(select(. != null)) | select(length > 0)
    | "; not covered: line " + (.[:10] | join(", "))' "$1/coverage-final.json"
}

settings_only() {
  local d="$1" name path sources=('*.py') siblings=()
  [ -e "$d/.git" ] || return 1
  [ "$2" = python ] || sources=('*.js' '*.mjs' '*.cjs' '*.jsx' '*.ts' '*.mts' '*.cts' '*.tsx' '*.svelte')
  while IFS= read -r name; do
    ! is_app_dir "$d/$name" || siblings+=(":(exclude,literal)$name")
  done < <(app_folders "$d")
  [ "${#siblings[@]}" -gt 0 ] || return 1
  while IFS= read -r -d '' path; do
    [ -f "$d/$path" ] || continue
    case "$2/$path" in
      */.*) ;;
      node/*/*) return 1 ;;
      node/*) is_node_setting "$path" || return 1 ;;
      *) return 1 ;;
    esac
  done < <(git -C "$d" ls-files -z --cached --others --exclude-standard -- "${sources[@]}" "${siblings[@]}")
}

is_app_dir() {
  local d="$1" x
  if [ -e "$d/.git" ]; then
    app_language "$d" >/dev/null
    return
  fi
  ! workspace_member "$d" || return 1
  [ -f "$d/package.json" ] && return 0
  [ -f "$d/Gemfile" ] && return 0
  [ -f "$d/pyproject.toml" ] && return 0
  [ -f "$d/Cargo.toml" ] && return 0
  [ -f "$d/Package.swift" ] && return 0
  for x in "$d"/*.xcodeproj "$d"/*.xcworkspace; do
    [ -e "$x" ] && return 0
  done
  [ -x "$d/test/run" ] && return 0
  return 1
}

at_repo_root() {
  if [ "${ROOT_ASKED:-}" != "$PWD" ]; then
    ROOT_ASKED="$PWD"
    AT_ROOT=0
    [ "$(pwd -P)" != "$(git rev-parse --show-toplevel 2>/dev/null)" ] || AT_ROOT=1
  fi
  [ "$AT_ROOT" -eq 1 ]
}

in_sibling_app() {
  local top="${1%%/*}"
  [ "$top" != "$1" ] || return 1
  at_repo_root || return 1
  if [ "${SIBLING_ASKED:-}" != "$PWD/$top" ]; then
    SIBLING_ASKED="$PWD/$top"
    IN_SIBLING=0
    ! is_app_dir "$PWD/$top" || IN_SIBLING=1
  fi
  [ "$IN_SIBLING" -eq 1 ]
}

sibling_apps() {
  local dir
  at_repo_root || return 0
  for dir in */; do
    if [ -d "$dir" ] && is_app_dir "$PWD/${dir%/}"; then
      printf '%s\n' "${dir%/}"
    fi
  done
}

lists_package() {
  jq -e --arg name "$2" '[.dependencies, .devDependencies, .peerDependencies] | any(type == "object" and has($name))' \
    "$1/package.json" >/dev/null 2>&1
}

app_language() {
  local d="$1" x node=0
  ! workspace_member "$d" || return 1
  for x in "$d"/Package.swift "$d"/*.xcodeproj "$d"/*.xcworkspace; do
    if [ -e "$x" ]; then
      echo ios
      return 0
    fi
  done
  if [ -f "$d/Gemfile" ] && { [ -f "$d/config/application.rb" ] || [ -f "$d/test/dummy/config/application.rb" ]; }; then
    echo rails
    return 0
  fi
  if [ -f "$d/Cargo.toml" ]; then
    echo rust
    return 0
  fi
  if [ -f "$d/pyproject.toml" ] && ! settings_only "$d" python; then
    echo python
    return 0
  fi
  if [ -f "$d/package.json" ] && ! settings_only "$d" node; then
    node=1
  fi
  if [ "$node" -eq 1 ] && lists_package "$d" svelte; then
    echo svelte
  elif [ "$node" -eq 1 ] && [ -f "$d/tsconfig.json" ]; then
    echo typescript
  elif [ "$node" -eq 1 ]; then
    echo javascript
  elif [ -f "$d/Gemfile" ]; then
    echo rails
  elif [ -x "$d/test/run" ]; then
    echo shell
  else
    return 1
  fi
}

selected_path() {
  local path="${1#./}" base="${1#./}"
  base="${base%%::*}"
  while [[ "$base" =~ ^(.+):[0-9]+(-[0-9]+)?$ ]]; do
    base="${BASH_REMATCH[1]}"
  done
  if [ ! -e "$path" ] && [ -e "$base" ]; then
    path="$base"
  fi
  printf '%s\n' "$path"
}

own_venvs() {
  local copy="$1" bin="$2" name app lang
  while IFS= read -r name; do
    app="$(cd "$copy/$name" && pwd)"
    lang="$(app_language "$app")" || continue
    [ -x "$bin/_$lang/_own_venv" ] || continue
    APP_DIR="$app" "$bin/_$lang/_own_venv" >/dev/null 2>&1 </dev/null || true
  done < <(
    echo .
    app_folders "$copy"
  )
}

option_names() {
  local want="$2" kind names
  while read -r kind names; do
    case "$kind" in
      as) option_names "$APPS_LIB/$names" "$want" ;;
      "$want") printf ' %s ' "$names" ;;
    esac
  done <"$1"
}

option_is() {
  local word="$1" kind="$2" list="$APPS_LIB/../_$3/lib/options.txt"
  [ -f "$list" ] || return 1
  [[ "$(option_names "$list" "$kind")" == *" $word "* ]]
}

value_follows() {
  option_is "$1" value "$2"
}

opens_value() {
  local word="$1" lang
  for lang in $2; do
    ! value_follows "$word" "$lang" || return 0
  done
  return 1
}

is_value() {
  [[ "$1" != -?* ]]
}

split_arguments() {
  local langs="$1" arg value=0
  shift
  SPLIT_OPTIONS=()
  SPLIT_WORDS=()
  SPLIT_ALL=0
  while [ "$#" -gt 0 ]; do
    arg="$1"
    shift
    if [ "$arg" = -- ]; then
      SPLIT_OPTIONS+=("$@")
      return
    fi
    if [ "$value" -eq 1 ]; then
      value=0
      if is_value "$arg"; then
        SPLIT_OPTIONS+=("$arg")
        continue
      fi
    fi
    case "$arg" in
      --all) SPLIT_ALL=1 ;;
      -?*)
        SPLIT_OPTIONS+=("$arg")
        if opens_value "$arg" "$langs"; then
          value=1
        fi
        ;;
      *) SPLIT_WORDS+=("$arg") ;;
    esac
  done
}

split_all() {
  printf '%s\n' "$SPLIT_ALL"
}

named_files() {
  local path
  for path in "$@"; do
    if [ -d "$path" ]; then
      git ls-files -z --cached --others --exclude-standard -- "$path" | tr '\0' '\n' || return 1
    else
      printf '%s\n' "$path"
    fi
  done
}
