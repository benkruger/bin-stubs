#!/usr/bin/env bash

workspace_member() {
  local d="${1%/}" parent
  [ -f "$d/Cargo.toml" ] && [ -f "$d/../Cargo.toml" ] || return 1
  parent="$(cd "$d/.." && pwd)"
  perl -MCwd=abs_path -MFile::Glob=bsd_glob -e '
    my ($root, $name) = @ARGV;
    $root = abs_path($root);
    sub manifest {
      open my $fh, "<", "$_[0]/Cargo.toml" or return "";
      local $/;
      my $text = <$fh>;
      return defined $text ? $text : "";
    }
    my $text = manifest($root);
    $text =~ /^\[workspace\][ \t]*$/m or exit 1;
    my ($table) = $text =~ /^\[workspace\][ \t]*\n(.*?)(?=^\[|\z)/ms;
    $table = "" unless defined $table;
    my %list;
    for my $key (qw(members exclude)) {
      my ($items) = $table =~ /^[ \t]*\Q$key\E[ \t]*=[ \t]*\[(.*?)\]/ms;
      $list{$key} = [defined $items ? $items =~ /["\x27]([^"\x27]*)["\x27]/g : ()];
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
    my @queue = $text =~ /^\[package\][ \t]*$/m ? (".") : ();
    chdir $root or exit 1;
    for my $glob (@{ $list{members} }) {
      for my $dir (bsd_glob($glob)) {
        push @queue, $dir if -f "$dir/Cargo.toml";
      }
    }
    our $key = qr/(?:\bpath|"path"|\x27path\x27)/;
    my %shared;
    my $owner = "";
    for my $line (split /\n/, $text) {
      if ($line =~ /^\s*\[\s*workspace\.dependencies\s*\]/) {
        $owner = "*";
      } elsif ($line =~ /^\s*\[\s*workspace\.dependencies\.([\w-]+)\s*\]/) {
        $owner = $1;
      } elsif ($line =~ /^\s*\[/) {
        $owner = "";
      } elsif ($owner eq "*" && $line =~ /^\s*([\w-]+)\s*(?:\.\s*$key\s*=|=\s*\{[^}]*$key\s*=)\s*["\x27]([^"\x27]+)/) {
        $shared{$1} = $2;
      } elsif ($owner ne "" && $owner ne "*" && $line =~ /^\s*$key\s*=\s*["\x27]([^"\x27]+)/) {
        $shared{$owner} = $1;
      }
    }
    sub dependencies {
      my ($dir, $shared) = @_;
      my ($table, @paths) = ("");
      for my $line (split /\n/, manifest($dir)) {
        if ($line =~ /^\s*\[\[?\s*([^\]]+?)\s*\]\]?/) {
          $table = $1;
          next;
        }
        next if $table =~ /\Aworkspace(?:\.|\z)/;
        while ($line =~ /$key\s*=\s*["\x27]([^"\x27]+)["\x27]/g) {
          push @paths, "$dir/$1";
        }
        my $kind = qr/(?:target\..+\.)?(?:dev-|build-)?dependencies/;
        my $name;
        if ($table =~ /\A$kind\z/) {
          ($name) = $line =~ /^\s*([\w-]+)\s*(?:\.\s*workspace\s*=|=\s*\{[^}]*\bworkspace\s*=)\s*true\b/;
        } elsif ($table =~ /\A$kind\.([\w-]+)\z/) {
          my $sub = $1;
          $name = $sub if $line =~ /^\s*workspace\s*=\s*true\b/;
        }
        push @paths, "$root/$shared->{$name}" if defined $name && defined $shared->{$name};
      }
      return @paths;
    }
    my %seen = map { $_ => 1 } @queue;
    while (defined(my $dir = shift @queue)) {
      for my $path (dependencies("$root/$dir", \%shared)) {
        my $real = abs_path($path);
        next unless defined $real && -f "$real/Cargo.toml" && index($real, "$root/") == 0;
        my $rel = substr($real, length("$root/"));
        next if $seen{$rel}++ || $excluded->($rel);
        exit 0 if $rel eq $name;
        push @queue, $rel;
      }
    }
    exit 1;
  ' "$parent" "${d##*/}"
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
      node/*.config.* | node/vitest.workspace.*) ;;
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

takes_value_python() {
  case "$1" in
    -p | -o | -W | -c | -k | -m | -r | --override-ini | --pythonwarnings | --config-file | --report-chars) return 0 ;;
    --capture | --pdbcls | --doctest-report | --doctest-glob | --lfnf | --last-failed-no-failures) return 0 ;;
    --log-disable | --maxfail | --max-warnings | --junitxml | --junit-xml | --junitprefix | --junit-prefix) return 0 ;;
    --ignore | --ignore-glob | --deselect | --confcutdir | --import-mode | --rootdir | --basetemp) return 0 ;;
    --pastebin | --durations | --durations-min | --verbosity | --tb | --show-capture | --color) return 0 ;;
    --code-highlight | --assert | --cache-show | --debug | --runpytest) return 0 ;;
    --log-level | --log-format | --log-date-format | --log-cli-level | --log-cli-format) return 0 ;;
    --log-cli-date-format | --log-file | --log-file-mode | --log-file-level | --log-file-format) return 0 ;;
    --log-file-date-format | --log-auto-indent) return 0 ;;
    --cov | --cov-report | --cov-config | --cov-fail-under | --cov-precision | --cov-context) return 0 ;;
    *) return 1 ;;
  esac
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

takes_value_typescript() {
  case "$1" in
    -c | -r | -t | -u | -p | --config | --root | --testNamePattern | --update | --project | --dir) return 0 ;;
    --api | --api.host | --api.port | --attachmentsDir | --bail | --browser | --browser.connectTimeout) return 0 ;;
    --browser.detailsPanelPosition | --browser.locators | --browser.name | --browser.trace) return 0 ;;
    --browser.traceView.mode | --changed | --configLoader | --coverage.changed) return 0 ;;
    --coverage.customProviderModule | --coverage.exclude | --coverage.htmlDir) return 0 ;;
    --coverage.ignoreClassMethods | --coverage.include | --coverage.processingConcurrency) return 0 ;;
    --coverage.provider | --coverage.reporter | --coverage.reportsDirectory) return 0 ;;
    --coverage.thresholds.autoUpdate | --coverage.thresholds.branches) return 0 ;;
    --coverage.thresholds.functions | --coverage.thresholds.lines | --coverage.thresholds.perFile) return 0 ;;
    --coverage.thresholds.statements | --coverage.watermarks.branches) return 0 ;;
    --coverage.watermarks.functions | --coverage.watermarks.lines | --coverage.watermarks.statements) return 0 ;;
    --diff | --diff.aAnnotation | --diff.aIndicator | --diff.bAnnotation | --diff.bIndicator) return 0 ;;
    --diff.commonIndicator | --diff.contextLines | --diff.emptyFirstOrLastLinePlaceholder) return 0 ;;
    --diff.maxDepth | --diff.truncateAnnotation | --diff.truncateThreshold | --environment) return 0 ;;
    --exclude | --execArgv | --expect.poll.interval | --expect.poll.timeout | --experimental) return 0 ;;
    --experimental.importDurations.limit | --experimental.importDurations.print) return 0 ;;
    --experimental.importDurations.thresholds.danger) return 0 ;;
    --experimental.importDurations.thresholds.warn | --experimental.vcsProvider) return 0 ;;
    --fsModuleCachePath | --inspect | --inspectBrk | --listTags | --maxConcurrency) return 0 ;;
    --maxWorkers | --mergeReports | --mode | --outputFile | --pool | --repeats | --reporter) return 0 ;;
    --reporters | --retry | --retry.condition | --retry.count | --retry.delay | --sequence) return 0 ;;
    --sequence.hooks | --sequence.seed | --sequence.setupFiles | --shard | --silent) return 0 ;;
    --slowTestThreshold | --tagsFilter | --tags-filter | --typecheck.checker) return 0 ;;
    --typecheck.spawnTimeout | --typecheck.tsconfig | --vmMemoryLimit) return 0 ;;
    *) return 1 ;;
  esac
}

takes_value_svelte() {
  takes_value_typescript "$1"
}

takes_value_javascript() {
  case "$1" in
    -r | -C | --require | --import | --loader | --experimental-loader | --env-file | --env-file-if-exists) return 0 ;;
    --conditions | --input-type | --watch-path | --experimental-config-file | --disable-warning) return 0 ;;
    --unhandled-rejections | --title | --localstorage-file | --redirect-warnings | --diagnostic-dir) return 0 ;;
    --test-reporter | --test-reporter-destination | --test-name-pattern | --test-skip-pattern) return 0 ;;
    --test-concurrency | --test-shard | --test-isolation | --test-global-setup | --test-rerun-failures) return 0 ;;
    --test-random-seed | --experimental-test-tag-filter | --test-coverage-include) return 0 ;;
    --test-coverage-exclude | --test-coverage-branches | --test-coverage-functions | --test-coverage-lines) return 0 ;;
    *) return 1 ;;
  esac
}

takes_value_rust() {
  case "$1" in
    -p | -j | -F | -Z | --package | --exclude | --exclude-from-test | --exclude-from-report | --jobs) return 0 ;;
    --profile | --features | --target | --color | --manifest-path | --bin | --example | --test | --bench) return 0 ;;
    -C | --target-dir | --config | --lockfile-path | --message-format) return 0 ;;
    --output-path | --output-dir | --failure-mode | --ignore-filename-regex | --coverage-watermark) return 0 ;;
    --fail-under-functions | --fail-under-lines | --fail-under-file-lines | --fail-under-regions) return 0 ;;
    --fail-uncovered-lines | --fail-uncovered-regions | --fail-uncovered-functions | --dep-coverage) return 0 ;;
    *) return 1 ;;
  esac
}

takes_value_ios() {
  case "$1" in
    -c | -j | -Xcc | -Xswiftc | -Xlinker | -Xcxx | -Xcov | -debug-info-format | --debug-info-format) return 0 ;;
    --package-path | --cache-path | --config-path | --security-path | --scratch-path | --swift-sdks-path) return 0 ;;
    --toolset | --pkg-config-path | --manifest-cache | --netrc-file | --resolver-fingerprint-checking) return 0 ;;
    --resolver-signing-entity-checking | --default-registry-url | --configuration | --triple | --sdk) return 0 ;;
    --toolchain | --swift-sdk | --sanitize | --explicit-target-dependency-import-check | --build-system) return 0 ;;
    --attachments-path | --jobs | --num-workers | --specifier | --filter | --skip | --xunit-output) return 0 ;;
    --coverage-format | --traits | --build-path | --test-product | -packageCachePath | -resultStreamPath) return 0 ;;
    -clonedSourcePackagesDirPath | -project | -target | -workspace | -scheme | -destination) return 0 ;;
    -destination-timeout | -configuration | -arch | -sdk | -enableAddressSanitizer | -enableThreadSanitizer) return 0 ;;
    -enableUndefinedBehaviorSanitizer | -enableCodeCoverage | -testLanguage | -testRegion | -derivedDataPath) return 0 ;;
    -resultBundlePath | -authenticationKeyPath | -authenticationKeyID | -authenticationKeyIssuerID) return 0 ;;
    -xcconfig | -testProductsPath | -xctestrun | -testPlan | -skip-testing | -only-testing) return 0 ;;
    -skip-test-configuration | -only-test-configuration | -maximum-concurrent-test-device-destinations) return 0 ;;
    -maximum-concurrent-test-simulator-destinations | -parallel-testing-enabled) return 0 ;;
    -parallel-testing-worker-count | -maximum-parallel-testing-workers | -test-iterations) return 0 ;;
    -test-repetition-relaunch-enabled | -collect-test-diagnostics | -test-enumeration-style) return 0 ;;
    -test-enumeration-format | -test-enumeration-output-path | -toolchain) return 0 ;;
    *) return 1 ;;
  esac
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
    javascript) return 1 ;;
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
