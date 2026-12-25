use strict;
use warnings;

our (%TOOLS, %RUNNERS, %RUNNER_DENY, %RUNNER_ALLOW);

%RUNNERS = map { $_ => 1 } qw(npx pnpm yarn npm bundle uv uvx xcrun corepack);
%RUNNER_DENY = (
  uv => { map { $_ => 1 } qw(sync add remove lock) },
  bundle => { map { $_ => 1 } qw(install update add lock remove clean cache package binstubs) },
);
%RUNNER_ALLOW = (
  npm => { map { $_ => 1 } qw(access adduser add-user audit bugs issues cache completion config c deprecate diff
    dist-tag dist-tags docs home doctor exec x explain why find-dupes fund get help hlep help-search init create innit
    ll la login logout ls list org ogr outdated owner author pack ping pkg prefix profile query repo root sbom search
    find s se set star stars team token undeprecate unstar version verison view info show v whoami trust hook) },
  pnpm => { map { $_ => 1 } qw(ls list ll la outdated why view info audit config exec dlx root bin help licenses) },
  yarn => { map { $_ => 1 } qw(why info list outdated config exec dlx bin help node licenses audit) },
);
my %RUNNER_VALUE = (
  uv => [qw(--extra --no-extra --group --no-group --only-group --no-editable-package --env-file -w --with
    --with-editable --with-requirements --package --python-platform --index --default-index -i --index-url
    --extra-index-url -f --find-links --index-strategy --keyring-provider -P --upgrade-package --upgrade-group
    --resolution --prerelease --prerelease-package --fork-strategy --exclude-newer --exclude-newer-package
    --no-sources-package --reinstall-package --link-mode -C --config-setting --config-settings-package
    --no-build-isolation-package --no-build-package --no-binary-package --cache-dir --refresh-package -p --python
    --color --tls-ca-store --allow-insecure-host --directory --project --config-file --from -c --constraints -b
    --build-constraints --overrides --torch-backend)],
  npm => [qw(-C -w -m -L), map { "--$_" } qw(_auth access allow-directory allow-file allow-git allow-remote
    allow-scripts also audit-level auth-type before ca cache cache-max cache-min cafile call cert cidr cpu depth diff
    diff-dst-prefix diff-src-prefix diff-unified editor expect-result-count expires fetch-retries fetch-retry-factor
    fetch-retry-maxtimeout fetch-retry-mintimeout fetch-timeout git globalconfig heading https-proxy include
    init-author-email init-author-name init-author-url init-license init-module init-type init-version
    install-strategy key libc local-address location lockfile-version loglevel logs-dir logs-max maxsockets message
    min-release-age min-release-age-exclude name node-gyp node-options noproxy omit only org orgs orgs-permission os
    otp pack-destination package packages packages-and-scopes-permission password prefix preid provenance-file proxy
    registry replace-registry-host save-prefix sbom-format sbom-type scope scopes script-shell searchexclude
    searchlimit searchopts searchstaleness shell tag tag-version-prefix token-description umask user-agent userconfig
    viewer which workspace)],
  pnpm => [qw(--package --allow-build --cpu --os --libc --env-file -C --dir --store-dir --state-dir --npmrc-auth-file
    --userconfig --workspace-packages --registry --https-proxy --http-proxy --no-proxy --reporter --loglevel -F
    --filter --filter-prod --test-pattern --changed-files-ignore-pattern --workspace-concurrency --find-by --depth)],
  yarn => [qw(--use-yarnrc --link-folder --global-folder --modules-folder --preferred-cache-folder --cache-folder
    --mutex --cwd --proxy --https-proxy --registry --network-concurrency --network-timeout --otp)],
  bundle => [qw(--gemfile --lockfile -j --jobs -r --retry --path --with --without --binstubs --target-rbconfig
    --trust-policy --cooldown)],
  xcrun => [qw(--sdk -sdk --toolchain -toolchain)],
  corepack => [qw(--install-directory -o --output)],
);
my %RUNNER_FLAG = (
  uv => [qw(--all-extras --no-dev --only-dev --no-default-groups --all-groups -m --module --no-editable --exact
    --no-env-file --isolated --active --no-sync --locked --frozen -s --script --gui-script --all-packages
    --no-project --no-index -U --upgrade --no-sources --reinstall --compile-bytecode --no-build-isolation --no-build
    --no-binary --require-build-hashes --no-require-build-hashes -n --no-cache --refresh --managed-python
    --no-managed-python --no-python-downloads -q --quiet -v --verbose --system-certs --offline --no-progress
    --no-config -h --help -V --version --lfs --dev)],
  npm => [qw(-y -n -d -dd -ddd -q -s -a -f -g -l -S -B -D -E -O -P -h -v --quiet --silent --verbose --help --no --ws),
    map { ("--$_", "--no-$_") } qw(all allow-same-version allow-scripts-pending allow-scripts-pin audit bin-links
      bypass-2fa color commit-hooks dangerously-allow-all-scripts description dev diff-ignore-all-space
      diff-name-only diff-no-prefix diff-text dry-run engine-strict force foreground-scripts format-package-lock fund
      git-tag-version global global-style if-present ignore-scripts include-attestations include-staged
      include-workspace-root init-private install-links json legacy-bundling legacy-peer-deps link long offline
      omit-lockfile-registry-resolved package-lock package-lock-only packages-all parseable prefer-dedupe
      prefer-offline prefer-online progress provenance read-only rebuild-bundle save save-bundle save-dev save-exact
      save-optional save-peer save-prod shrinkwrap sign-git-commit sign-git-tag strict-allow-scripts strict-peer-deps
      strict-ssl timing unicode update-notifier usage version versions workspaces workspaces-update yes)],
  pnpm => [qw(-v --version -c --shell-mode -y --yes --ignore-workspace --color --aggregate-output --dry-run
    --fail-if-no-match --no-fail-if-no-match --if-present --include-workspace-root --no-include-workspace-root --json
    --no-progress --no-sort --parallel --reverse --sort --stream --use-stderr -h --help -r --recursive -s --sequential
    --silent -w --workspace-root -g --global --long --parseable -P --prod -D --dev --no-optional)],
  yarn => [qw(--no-default-rc --verbose --offline --prefer-offline --enable-pnp --pnp --disable-pnp --strict-semver
    --json --ignore-scripts --har --ignore-platform --ignore-engines --ignore-optional --force --skip-integrity-check
    --check-files --no-bin-links --flat --prod --production --no-lockfile --pure-lockfile --frozen-lockfile
    --update-checksums --link-duplicates --emoji -s --silent --no-progress --non-interactive
    --scripts-prepend-node-path --no-node-version-check --focus -v --version -h --help --immutable)],
  bundle => [qw(--verbose -V --no-color --quiet --local --force --redownload --full-index --frozen --deployment --clean
    --no-cache --no-prune --no-lock --prefer-local --standalone -v --version -h --help --keep-file-descriptors
    --no-keep-file-descriptors)],
  xcrun => [qw(-h --help --version -v --verbose -l --log -f --find -find -r --run -run -n --no-cache -k --kill-cache
    --show-sdk-path --show-sdk-version --show-sdk-build-version --show-sdk-platform-path --show-sdk-platform-version
    --show-toolchain-path)],
  corepack => [qw(--all -g --global --version -v --help -h --json)],
);
$RUNNER_VALUE{npx} = [qw(-p), @{ $RUNNER_VALUE{npm} }];
$RUNNER_FLAG{npx} = $RUNNER_FLAG{npm};
$RUNNER_VALUE{uvx} = $RUNNER_VALUE{uv};
$RUNNER_FLAG{uvx} = $RUNNER_FLAG{uv};
my %RUNNER_CALL = (npm => "-c --call", npx => "-c --call", pnpm => "-c --shell-mode");

my %RAKE_OPTS = (
  (map { $_ => "" } qw(-A -B -n -m -N -q -s -g -G -t -v -X --all --build-all --comments --dry-run --multitask
    --no-search --nosearch --quiet --rules --silent --system --no-system --nosystem --verbose
    --no-deprecation-warnings --trace --backtrace)),
  (map { $_ => "x" } qw(-D -P -T -V -W -h -H -e -p --describe --prereqs --tasks --version --where --help --execute
    --execute-print)),
  (map { $_ => "r" } qw(-E -I -R -r --execute-continue --libdir --rakelibdir --rakelib --require
    --suppress-backtrace)),
  (map { $_ => "p" } qw(-C -f -j --directory --rakefile --jobs --job-stats)),
);

sub check_rake {
  my ($args, $i) = @_;
  my @tasks;
  for (my $k = $i + 1; $k < @$args; $k++) {
    my $w = $args->[$k];
    block("expansion") unless $w->{lit};
    my $t = $w->{t};
    my $takes = sub {
      my ($kind) = @_;
      return $kind eq "r" || ($kind eq "p" && $k + 1 < @$args && $args->[$k + 1]{t} !~ /\A-./s);
    };
    if ($t =~ /\A(--[^=]+)(=.*)?\z/s) {
      my $kind = $RAKE_OPTS{$1} // block("rake test");
      return if $kind eq "x";
      $k++ if !defined $2 && $takes->($kind);
    } elsif ($t =~ /\A-./s) {
      for my $n (1 .. length($t) - 1) {
        my $kind = $RAKE_OPTS{ "-" . substr($t, $n, 1) } // block("rake test");
        return if $kind eq "x";
        next if $kind eq "";
        $k++ if $n == length($t) - 1 && $takes->($kind);
        last;
      }
    } elsif ($t ne "-" && $t !~ /\A\w+=/) {
      push @tasks, $t;
    }
  }
  block("zeitwerk:check") if grep { /\A(?:rake:|\^+)?zeitwerk:check(?:\[|\z)/ } @tasks;
  block("rake test") if !@tasks || grep { /\A(?:rake:|\^+)?(?:test|default)(?:[:\[]|\z)/ && $_ ne "test:prepare" } @tasks;
}

sub ruby_script {
  my ($args, $k) = @_;
  while ($k < @$args) {
    my $w = $args->[$k];
    my $t = $w->{t};
    block("expansion") unless $w->{lit} || (defined $w->{name} && $t !~ /\A-/);
    return $k if $t !~ /\A-./s;
    return $k + 1 if $t eq "--";
    my $step = 1;
    if ($t !~ /\A--/) {
      for my $n (1 .. length($t) - 1) {
        my $c = substr($t, $n, 1);
        return -1 if $c eq "e";
        if (index("IrCE", $c) >= 0) {
          $step = 2 if $n == length($t) - 1;
          last;
        }
        last if index("FxiKW0", $c) >= 0;
      }
    }
    $k += $step;
  }
  return $k;
}

my %EDITORS = (
  sed => { inplace => "iI", rest => "efl", next => "efl" },
  gsed => { inplace => "i", rest => "efl", next => "efl" },
  perl => { inplace => "i", rest => "IMmxCdDVFeE", next => "eE", digits => "0l", script => 1 },
  ruby => { inplace => "i", rest => "IrCExFKWTe", next => "IrCEe", digits => "0", script => 1 },
);

sub awk_in_place {
  my ($args, $i) = @_;
  for my $k ($i + 1 .. $#$args) {
    my $t = $args->[$k]{t};
    my $lib = $t =~ /\A(?:-[il]|--include|--load)\z/ ? ($args->[$k + 1] // { t => "" })->{t}
      : $t =~ /\A(?:-[il]|--include=|--load=)(.+)\z/s ? $1 : undef;
    return 1 if defined $lib && $lib =~ /\Ainplace(?:\.awk)?\z/;
  }
  return 0;
}

sub in_place {
  my ($args, $i, $word) = @_;
  return awk_in_place($args, $i) if $word eq "awk" || $word eq "gawk";
  my $tool = $EDITORS{$word} or return 0;
  my $k = $i + 1;
  while ($k < @$args) {
    my $w = $args->[$k];
    if (!$w->{lit}) {
      last if $tool->{script};
      $k++;
      next;
    }
    my $t = $w->{t};
    last if $t eq "--";
    if ($t =~ /\A--/) {
      return 1 if !$tool->{script} && $t =~ /\A--in-place(?:=|\z)/;
      $k++;
      next;
    }
    if ($t !~ /\A-./s) {
      last if $tool->{script};
      $k++;
      next;
    }
    my $step = 1;
    my $n = 1;
    while ($n < length $t) {
      my $c = substr($t, $n++, 1);
      return 1 if index($tool->{inplace}, $c) >= 0;
      if (index($tool->{digits} // "", $c) >= 0) {
        $n += length $1 if substr($t, $n) =~ /\A(x[0-9A-Fa-f]*|[0-7]*)/;
        next;
      }
      if (index($tool->{rest}, $c) >= 0) {
        $step = 2 if $n == length($t) && index($tool->{next}, $c) >= 0;
        last;
      }
    }
    $k += $step;
  }
  return 0;
}

sub found_path {
  my ($w) = @_;
  return { %{ unknown($w) }, found => index($w->{t}, "{}") == 0 };
}

sub check_python {
  my ($args, $i, $xargs) = @_;
  $i++;
  while ($i < @$args) {
    my $w = $args->[$i];
    return if $w->{found};
    block("expansion") unless defined $w->{name};
    my $t = $w->{t};
    return if $t !~ /\A-/ || $t eq "--" || $t eq "-";
    block("expansion") unless $w->{lit};
    my $cluster = substr($t, 1);
    if ($cluster =~ /\A-/) {
      $i++;
      next;
    }
    while ($cluster ne "") {
      my $letter = substr($cluster, 0, 1, "");
      return if $letter eq "c";
      if ($letter eq "m") {
        my $module = $cluster ne "" ? { t => $cluster, lit => 1 } : $args->[$i + 1];
        return unless $module;
        block("expansion") unless $module->{lit};
        my @rest = @$args[($cluster ne "" ? $i + 1 : $i + 2) .. $#$args];
        block($module->{t}) if $TOOLS{ $module->{t} } && ($xargs || !only_tells($module->{t}, @rest));
        check_argv([{ %$module, name => $module->{t} }, @rest], undef) if $module->{t} =~ /\A(?:pip[0-9.]*|uv)\z/;
        return;
      }
      if ($letter eq "W" || $letter eq "X") {
        $i++ if $cluster eq "";
        last;
      }
    }
    $i++;
  }
}

my %LAUNCHERS = (
  rustup => { verb => "run", value => "", skip => 1 },
  rbenv => { verb => "exec", value => "" },
  mise => { verb => "exec x", value => "-C --cd -E --env -j --jobs" },
  poetry => { verb => "run", value => "-C --directory -P --project" },
  pipx => { verb => "run", value => "--spec --python --pip-args -i --index-url --with" },
);
my $WATCH_VALUE = "-n --interval -q --equexit -s --shotsdir";
my $PARALLEL_VALUE = "-j --jobs -P --max-procs -a --arg-file -C --colsep -I -i -d --delimiter -E -n --max-args -N -L
  --max-lines -s --max-chars -S --sshlogin --sshloginfile --slf --delay --timeout --retries --joblog --results --res
  --tmpdir --workdir --wd --halt --halt-on-error --load --memfree --nice --tagstring --basefile --bf --return --env
  --block --recstart --recend --shuf-seed --profile -J --semaphore-name --id --compress-program";

sub named {
  return map { $_ => 1 } split " ", $_[0];
}

sub past_options {
  my ($args, $i, $value) = @_;
  $i += $value->{ $args->[$i]{t} } ? 2 : 1 while $i < @$args && $args->[$i]{t} =~ /\A-./s && $args->[$i]{t} ne "--";
  return $i > @$args ? scalar @$args : $i;
}

sub shell_text {
  return join " ", map { $_->{lit} ? $_->{t} : $_->{text} // "\"\$x\"" } @_;
}

sub check_launcher {
  my ($args, $i, $word) = @_;
  my $how = $LAUNCHERS{$word} or return 0;
  my %value = named($how->{value});
  my %verb = named($how->{verb});
  my $k = past_options($args, $i + 1, \%value);
  return 0 unless $k < @$args && $verb{ $args->[$k]{t} };
  my $from = $k + 1;
  $k = past_options($args, $from, \%value) + ($how->{skip} // 0);
  if ($word eq "mise") {
    my ($end) = grep { $args->[$_]{t} eq "--" } $from .. $#$args;
    for my $n ($from .. ($end // @$args) - 1) {
      check_text(shell_text($args->[$n + 1])) if $args->[$n]{t} =~ /\A(?:-c|--command)\z/ && $n < $#$args;
      check_text($1) if $args->[$n]{t} =~ /\A--command=(.*)\z/s;
    }
    $k++ while !defined $end && $k < @$args && $args->[$k]{t} =~ /@/;
    $k = $end if defined $end;
  }
  $k++ if $k < @$args && $args->[$k]{t} eq "--";
  return 1 if $k >= @$args;
  my $first = $args->[$k];
  $first = { %$first, name => $1 } if $word eq "pipx" && $first->{lit} && $first->{name} =~ /\A([^=<>~!@\[]+)/;
  check_argv([$first, @$args[$k + 1 .. $#$args]], undef);
  return 1;
}

sub check_watch {
  my ($args, $i) = @_;
  my $k = past_options($args, $i + 1, { named($WATCH_VALUE) });
  my $direct = grep { $_->{t} =~ /\A(?:--exec|-[a-zA-Z]*x)\z/ } @$args[$i + 1 .. $k - 1];
  $k++ if $k < @$args && $args->[$k]{t} eq "--";
  return if $k >= @$args;
  return check_argv([@$args[$k .. $#$args]], undef) if $direct;
  check_text(shell_text(@$args[$k .. $#$args]));
}

sub check_parallel {
  my ($args, $i) = @_;
  my $k = past_options($args, $i + 1, { named($PARALLEL_VALUE) });
  $k++ if $k < @$args && $args->[$k]{t} eq "--";
  my @command;
  push @command, $args->[$k++] while $k < @$args && $args->[$k]{t} !~ /\A:{3,4}\+?\z/;
  return check_text(shell_text(@command)) if @command;
  return unless $k < @$args && $args->[$k]{t} =~ /\A:{3}\+?\z/;
  check_text($_->{t}) for grep { $_->{lit} } @$args[$k + 1 .. $#$args];
}

sub check_fd {
  my ($args, $i) = @_;
  my ($at) = grep { $args->[$_]{t} =~ /\A(?:-x|-X|--exec|--exec-batch)\z/ } $i + 1 .. $#$args;
  return unless defined $at;
  my @run;
  for my $w (@$args[$at + 1 .. $#$args]) {
    last if $w->{t} eq ";";
    push @run, $w->{t} =~ m{\{(?:|/|//|\.|/\.)\}} ? found_path($w) : $w;
  }
  check_argv(\@run, undef) if @run;
}

my %BUNDLE_VERBS = (
  (map { $_ => $_ } qw(add binstubs cache check clean config console doctor env exec fund help info init install issue
    licenses list lock open outdated platform plugin pristine remove show update version)),
  c => "check", i => "install", ls => "list", package => "cache", pack => "cache", e => "exec", ex => "exec",
  exe => "exec",
);

sub bundle_verb {
  my ($verb) = @_;
  return $BUNDLE_VERBS{$verb} if $BUNDLE_VERBS{$verb};
  my %hits = map { $BUNDLE_VERBS{$_} => 1 } grep { index($_, $verb) == 0 } keys %BUNDLE_VERBS;
  return keys %hits == 1 ? (keys %hits)[0] : $verb;
}

sub runner_verb {
  my ($runner, $words) = @_;
  my ($verb, @rest) = @$words;
  my @named = grep { !/\A-/ } @rest;
  if ($runner eq "npm") {
    my $self_update = $verb =~ /\A(?:install|i|in)\z/ && (grep { /\A(?:-g|--global)\z/ } @rest)
      && @named && !(grep { !/\Anpm(?:@|\z)/ } @named);
    block("package-manager") unless $RUNNER_ALLOW{npm}{$verb} || $self_update;
    block("package-manager") if $verb =~ /\Aver/ && @named;
    block("package-manager") if $verb eq "audit" && grep { $_ eq "fix" } @rest;
  } elsif ($runner eq "uv") {
    my $checking = grep { /\A(?:--check|--dry-run)\z/ } @rest;
    block("package-manager") if $RUNNER_DENY{uv}{$verb} && !$checking;
    block("package-manager") if $verb eq "pip" && @named && $named[0] =~ /\A(?:install|uninstall|sync|compile)\z/;
    block("package-manager") if $verb eq "tool" && @named && $named[0] =~ /\A(?:install|upgrade)\z/;
  } elsif ($runner eq "bundle") {
    block("package-manager") if $RUNNER_DENY{bundle}{$verb};
  } elsif ($RUNNER_ALLOW{$runner}) {
    block("package-manager") unless $RUNNER_ALLOW{$runner}{$verb} || $verb =~ /\A-/;
    block("package-manager") if $verb eq "audit" && grep { /\A(?:fix|--fix)\z/ } @rest;
  }
}

my %INSTALLER_VALUE = (
  pip => "--python --log --keyring-provider --proxy --retries --timeout --exists-action --trusted-host --cert
    --client-cert --cache-dir --use-feature --use-deprecated --resume-retries",
  gem => "-C --config-file",
  pipx => "",
);

sub check_installer {
  my ($args, $i, $word) = @_;
  my ($tool) = $word =~ /\A(pipx?|gem)[0-9.]*\z/ or return;
  my $k = past_options($args, $i + 1, { named($INSTALLER_VALUE{$tool}) });
  return if $k >= @$args;
  my $verb = $args->[$k]{t};
  block("package-manager") if $verb =~ /\A(?:install|uninstall|update)\z/;
  block("package-manager") if $tool eq "pipx" && $verb =~ /\A(?:(?:un)?in(?:stall|ject)|upgrade|reinstall)/;
  block("package-manager") if $tool eq "gem" && ($verb eq "i" || $verb =~ /\A(?:ins|uni|upd)/);
}

sub check_runner {
  my ($args, $from, $i) = @_;
  my $runner = $args->[$from]{name};
  my %value = map { $_ => 1 } @{ $RUNNER_VALUE{$runner} || [] };
  my %flag = map { $_ => 1 } @{ $RUNNER_FLAG{$runner} || [] };
  my %call = map { $_ => 1 } split / /, $RUNNER_CALL{$runner} // "";
  while ($i < @$args && $args->[$i]{t} =~ /\A-/) {
    my $t = $args->[$i]{t};
    return $i + 1 if $t eq "--";
    if ($call{$t}) {
      check_text(joined($args->[$i + 1] // { t => "", lit => 1 }));
      return -1;
    }
    if ($t =~ /\A--call=(.*)\z/s) {
      block("expansion") unless $args->[$i]{lit};
      check_text($1);
      return -1;
    }
    my $known = $value{$t} || $flag{$t} || $t =~ /\A--no-|=/ || ($t =~ /\A(-[^-])./s && $value{$1});
    if (!$known && $i + 2 < @$args && $args->[$i + 1]{t} !~ /\A-/) {
      check_argv([@$args[$from .. $i - 1], @$args[$i + 2 .. $#$args]], undef);
    }
    $i += $value{$t} ? 2 : 1;
  }
  return $i;
}

1;
