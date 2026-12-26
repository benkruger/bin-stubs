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
    our %shared;
    my %list;
    for my $entry (grep { $_->{type} eq "string" } @top) {
      my ($table, $key, @rest) = @{ $entry->{path} };
      next unless $table eq "workspace" && @rest;
      push @{ $list{$key} }, $entry->{value} if $rest[0] eq "[]";
      $shared{ $rest[0] } = $entry->{value} if $key eq "dependencies" && @rest == 2 && $rest[1] eq "path";
    }
    my $matches = sub {
      my ($path, $glob) = @_;
      $glob =~ s{\A\./|/+\z}{}g;
      (my $re = quotemeta $glob) =~ s/\\\*/[^\/]*/g;
      $re =~ s/\\\?/[^\/]/g;
      return $path =~ /\A$re\z/;
    };
    my $excluded = sub { my $p = shift; grep { $matches->($p, $_) } @{ $list{exclude} } };
    exit 1 if $excluded->($name);
    exit 0 if grep { $matches->($name, $_) } @{ $list{members} };
    my @queue = (grep { $_->{path}[0] eq "package" } @top) ? (".") : ();
    chdir $root or exit 1;
    for my $glob (@{ $list{members} }) {
      for my $dir (bsd_glob($glob)) {
        push @queue, $dir if -f "$dir/Cargo.toml";
      }
    }
    sub dependencies {
      my ($dir) = @_;
      my @paths;
      for my $entry (manifest($dir)) {
        my ($type, $value, @path) = (@$entry{qw(type value)}, @{ $entry->{path} });
        next if $path[0] eq "workspace";
        push @paths, "$dir/$value" if $type eq "string" && $path[-1] eq "path";
        next unless @path > 2 && $path[-1] eq "workspace" && $value eq "true";
        next unless $path[-3] =~ /\A(?:dev-|build-)?dependencies\z/ && defined $shared{ $path[-2] };
        push @paths, "$root/$shared{ $path[-2] }";
      }
      return @paths;
    }
    my %seen = map { $_ => 1 } @queue;
    while (defined(my $dir = shift @queue)) {
      for my $path (dependencies("$root/$dir")) {
        my $real = abs_path($path);
        next unless defined $real && -f "$real/Cargo.toml" && index($real, "$root/") == 0;
        my $rel = substr($real, length("$root/"));
        next if $seen{$rel}++ || $excluded->($rel);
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
      bin | tests | checks | node_modules | vendor | target | .*) continue ;;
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
    webpack.* | knexfile.* | newrelic.* | codegen.* | dangerfile.*) return 0 ;;
    *) return 1 ;;
  esac
}

tests_a_setting() {
  local dir="" stem="${1##*/}" at ext
  [ "$stem" = "$1" ] || dir="${1%/*}/"
  stem="${stem%.*}"
  stem="${stem%.test}"
  stem="${stem%.spec}"
  for at in "src/${dir#tests/}$stem" "${dir#tests/}$stem"; do
    for ext in js ts mjs cjs mts cts jsx tsx; do
      if [ -f "$at.$ext" ] && is_node_setting "$at.$ext"; then
        return 0
      fi
    done
  done
  return 1
}

linked_source() {
  local top real
  [ -L "$1" ] || return 1
  top="$(pwd -P)/"
  real="$(realpath "$1" 2>/dev/null)" || return 1
  [ "${real#"$top"}" != "$real" ] || return 1
  real="${real#"$top"}"
  ! in_sibling_app "$real" || return 1
  is_source "$real" || return 1
  [ -n "$(git ls-files --cached --others --exclude-standard -- ":(literal)$real")" ]
}

no_coverage() {
  if [ -L "$1" ]; then
    printf '%s links to a file bin/test does not measure in this app; import that file or move it in\n' "$1"
  else
    printf '%s has no coverage row (need 100%%)\n' "$1"
  fi
}

uncovered_lines() {
  [ -f "$1/coverage-final.json" ] || return 0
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
      */.* | python/conftest.py) ;;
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

option_in() {
  [[ " ${2//$'\n'/ } " == *" $1 "* ]]
}

VALUES_python="-p -o -W -c -k -m -r --override-ini --pythonwarnings --config-file --report-chars --capture --pdbcls
--doctest-report --doctest-glob --lfnf --last-failed-no-failures --log-disable --maxfail --max-warnings
--junitxml --junit-xml --junitprefix --junit-prefix --ignore --ignore-glob --deselect --confcutdir
--import-mode --rootdir --basetemp --pastebin --durations --durations-min --verbosity --tb --show-capture
--color --code-highlight --assert --cache-show --debug --runpytest --log-level --log-format
--log-date-format --log-cli-level --log-cli-format --log-cli-date-format --log-file --log-file-mode
--log-file-level --log-file-format --log-file-date-format --log-auto-indent --cov --cov-report --cov-config
--cov-fail-under --cov-precision --cov-context"

takes_value_python() {
  option_in "$1" "$VALUES_python"
}

RAILS_LONG="name= seed= include= exclude= skip= server= profile= rake= rerun= environment= backtrace defer-output
fail-fast color no-color help version verbose quiet show-skips bisect pride"

rails_long() {
  local word="${1#--}" name hit=""
  word="${word//_/-}"
  for name in $RAILS_LONG; do
    if [ "${name%=}" = "$word" ]; then
      printf '%s\n' "$name"
      return 0
    fi
  done
  for name in $RAILS_LONG; do
    case "${name%=}" in
      "$word"*)
        [ -z "$hit" ] || return 1
        hit="$name"
        ;;
    esac
  done
  [ -n "$hit" ] || return 1
  printf '%s\n' "$hit"
}

takes_value_rails() {
  local name
  case "$1" in
    -n | -s | -i | -e | -S | -r) return 0 ;;
    --?*)
      name="$(rails_long "$1")" || return 1
      [[ "$name" == *= ]]
      ;;
    *) return 1 ;;
  esac
}

VALUES_typescript="-c -r -t -u -p --config --root --testNamePattern --update --project --dir --api --api.host --api.port
--attachmentsDir --bail --browser --browser.connectTimeout --browser.detailsPanelPosition --browser.locators
--browser.name --browser.trace --browser.traceView.mode --changed --configLoader --coverage.changed
--coverage.customProviderModule --coverage.exclude --coverage.htmlDir --coverage.ignoreClassMethods
--coverage.include --coverage.processingConcurrency --coverage.provider --coverage.reporter
--coverage.reportsDirectory --coverage.thresholds.autoUpdate --coverage.thresholds.branches
--coverage.thresholds.functions --coverage.thresholds.lines --coverage.thresholds.perFile
--coverage.thresholds.statements --coverage.watermarks.branches --coverage.watermarks.functions
--coverage.watermarks.lines --coverage.watermarks.statements --diff --diff.aAnnotation --diff.aIndicator
--diff.bAnnotation --diff.bIndicator --diff.commonIndicator --diff.contextLines
--diff.emptyFirstOrLastLinePlaceholder --diff.maxDepth --diff.truncateAnnotation --diff.truncateThreshold
--environment --exclude --execArgv --expect.poll.interval --expect.poll.timeout --experimental
--experimental.importDurations.limit --experimental.importDurations.print
--experimental.importDurations.thresholds.danger --experimental.importDurations.thresholds.warn
--experimental.vcsProvider --fsModuleCachePath --inspect --inspectBrk --listTags --maxConcurrency
--maxWorkers --mergeReports --mode --outputFile --pool --repeats --reporter --reporters --retry
--retry.condition --retry.count --retry.delay --sequence --sequence.hooks --sequence.seed
--sequence.setupFiles --shard --silent --slowTestThreshold --tagsFilter --tags-filter --typecheck.checker
--typecheck.spawnTimeout --typecheck.tsconfig --vmMemoryLimit"

takes_value_typescript() {
  option_in "$1" "$VALUES_typescript"
}

takes_value_svelte() {
  takes_value_typescript "$1"
}

VALUES_javascript="-r -C --require --import --loader --experimental-loader --env-file --env-file-if-exists --conditions
--input-type --watch-path --experimental-config-file --disable-warning --unhandled-rejections --title
--localstorage-file --redirect-warnings --diagnostic-dir --test-reporter --test-reporter-destination
--test-name-pattern --test-skip-pattern --test-concurrency --test-shard --test-isolation --test-global-setup
--test-rerun-failures --test-random-seed --experimental-test-tag-filter --test-coverage-include
--test-coverage-exclude --test-coverage-branches --test-coverage-functions --test-coverage-lines"

takes_value_javascript() {
  option_in "$1" "$VALUES_javascript"
}

VALUES_rust="-p -j -F -Z --package --exclude --exclude-from-test --exclude-from-report --jobs --profile --features
--target --color --manifest-path --bin --example --test --bench -C --target-dir --config --lockfile-path
--message-format --output-path --output-dir --failure-mode --ignore-filename-regex --coverage-watermark
--fail-under-functions --fail-under-lines --fail-under-file-lines --fail-under-regions
--fail-uncovered-lines --fail-uncovered-regions --fail-uncovered-functions --dep-coverage"

takes_value_rust() {
  option_in "$1" "$VALUES_rust"
}

VALUES_ios="-c -j -Xcc -Xswiftc -Xlinker -Xcxx -Xcov -debug-info-format --debug-info-format --package-path --cache-path
--config-path --security-path --scratch-path --swift-sdks-path --toolset --pkg-config-path --manifest-cache
--netrc-file --resolver-fingerprint-checking --resolver-signing-entity-checking --default-registry-url
--configuration --triple --sdk --toolchain --swift-sdk --sanitize --explicit-target-dependency-import-check
--build-system --attachments-path --jobs --num-workers --specifier --filter --skip --xunit-output
--coverage-format --traits --build-path --test-product -packageCachePath -resultStreamPath
-clonedSourcePackagesDirPath -project -target -workspace -scheme -destination -destination-timeout
-configuration -arch -sdk -enableAddressSanitizer -enableThreadSanitizer -enableUndefinedBehaviorSanitizer
-enableCodeCoverage -testLanguage -testRegion -derivedDataPath -resultBundlePath -authenticationKeyPath
-authenticationKeyID -authenticationKeyIssuerID -xcconfig -testProductsPath -xctestrun -testPlan
-skip-testing -only-testing -skip-test-configuration -only-test-configuration
-maximum-concurrent-test-device-destinations -maximum-concurrent-test-simulator-destinations
-parallel-testing-enabled -parallel-testing-worker-count -maximum-parallel-testing-workers -test-iterations
-test-repetition-relaunch-enabled -collect-test-diagnostics -test-enumeration-style -test-enumeration-format
-test-enumeration-output-path -toolchain"

takes_value_ios() {
  option_in "$1" "$VALUES_ios"
}

value_follows() {
  local word="$1" lang="$2" rest letter
  declare -F "takes_value_$lang" >/dev/null || return 1
  case "$word" in
    --*=* | - | --) return 1 ;;
    --* | -?)
      "takes_value_$lang" "$word"
      return
      ;;
  esac
  rest="${word#-}"
  case "$lang" in
    typescript | svelte)
      "takes_value_$lang" "-${rest: -1}"
      return
      ;;
    ios)
      "takes_value_$lang" "$word"
      return
      ;;
  esac
  while [ -n "$rest" ]; do
    letter="${rest:0:1}"
    rest="${rest:1}"
    if "takes_value_$lang" "-$letter"; then
      [ -z "$rest" ]
      return
    fi
  done
  return 1
}

value_takes_dash() {
  local name
  [ "$2" = rails ] || return 1
  case "$1" in
    --?*)
      name="$(rails_long "$1")" || return 1
      case "$name" in
        profile= | rake= | rerun=) return 1 ;;
      esac
      ;;
    -*r) return 1 ;;
  esac
  return 0
}

opens_value() {
  local word="$1" lang found=1
  OPENS_DASH=0
  for lang in $2; do
    if value_follows "$word" "$lang"; then
      found=0
      ! value_takes_dash "$word" "$lang" || OPENS_DASH=1
    fi
  done
  return "$found"
}

is_value() {
  [ "$OPENS_DASH" -eq 1 ] || [[ "$1" != -?* ]]
}

split_arguments() {
  local langs="$1" arg value=0
  shift
  SPLIT_OPTIONS=()
  SPLIT_WORDS=()
  SPLIT_ALL=0
  OPENS_DASH=0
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
    elif [ -e "$path" ] || [ -L "$path" ]; then
      printf '%s\n' "$path"
    else
      echo "no such file or folder: $path" >&2
      return 1
    fi
  done
}
