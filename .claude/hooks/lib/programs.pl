use strict;
use warnings;

our (%RUNNERS, %BUNDLE_VERBS);

my %NPM_READS = map { $_ => 1 } qw(access adduser add-user audit bugs issues cache completion config c deprecate diff
  dist-tag dist-tags docs home doctor exec x explain why find-dupes fund get help help-search init create ll la login
  logout ls list org outdated owner author pack ping pkg prefix profile query repo root sbom search find s se set star
  stars team token undeprecate unstar version view info show v whoami trust hook);
my %UV_CHANGES = map { $_ => 1 } qw(sync add remove lock);
my %BUNDLE_CHANGES = map { $_ => 1 } qw(install update add lock remove clean cache binstubs);
%BUNDLE_VERBS = (i => "install", package => "cache", pack => "cache", e => "exec");

%RUNNERS = (
  uv => { map { $_ => 1 } qw(--extra --group --no-group --only-group --env-file --with --with-editable
    --with-requirements --package --python-platform --index --default-index --index-url --extra-index-url --cache-dir
    -p --python --directory --project --config-file --from -c --constraints) },
  npm => { map { $_ => 1 } qw(-C --prefix -w --workspace --registry --loglevel --omit --include --cache --userconfig
    --tag --otp --depth --package) },
  bundle => { map { $_ => 1 } qw(--gemfile -j --jobs -r --retry --path --with --without) },
  xcrun => { map { $_ => 1 } qw(--sdk -sdk --toolchain -toolchain) },
);
$RUNNERS{npx} = { -p => 1, %{ $RUNNERS{npm} } };
$RUNNERS{uvx} = $RUNNERS{uv};

my %LAUNCHERS = (rustup => ["run", 1], rbenv => ["exec", 0], poetry => ["run", 0], pipx => ["run", 0]);

sub past_options {
  my ($args, $i, $value) = @_;
  $i += $value->{ $args->[$i]{t} } ? 2 : 1 while $i < @$args && $args->[$i]{t} =~ /\A-/;
  return $i > @$args ? scalar @$args : $i;
}

sub check_launcher {
  my ($args, $i, $word) = @_;
  my $how = $LAUNCHERS{$word} or return 0;
  my ($verb, $skip) = @$how;
  my $k = past_options($args, $i + 1, {});
  return 0 unless $k < @$args && $args->[$k]{t} eq $verb;
  $k = past_options($args, $k + 1, {}) + $skip;
  check_argv([@$args[$k .. $#$args]], undef);
  return 1;
}

sub check_verb {
  my ($runner, $verb, @rest) = @_;
  my @named = grep { !/\A-/ } @rest;
  if ($runner eq "npm") {
    my $self_update = $verb =~ /\A(?:install|i)\z/ && (grep { /\A(?:-g|--global)\z/ } @rest)
      && @named && !(grep { !/\Anpm(?:@|\z)/ } @named);
    block("package-manager") unless $NPM_READS{$verb} || $self_update;
    block("package-manager") if $verb eq "version" && @named;
    block("package-manager") if $verb eq "audit" && grep { $_ eq "fix" } @rest;
  } elsif ($runner eq "uv") {
    block("package-manager") if $UV_CHANGES{$verb} && !grep { /\A(?:--check|--dry-run)\z/ } @rest;
    block("package-manager") if $verb eq "pip" && @named && $named[0] =~ /\A(?:install|uninstall|sync|compile)\z/;
    block("package-manager") if $verb eq "tool" && @named && $named[0] =~ /\A(?:install|upgrade)\z/;
  } elsif ($runner eq "bundle") {
    block("package-manager") if $BUNDLE_CHANGES{$verb};
  }
}

sub check_installer {
  my ($args, $i, $word) = @_;
  return unless $word =~ /\A(?:pipx?|gem)[0-9.]*\z/;
  my $k = past_options($args, $i + 1, {});
  block("package-manager") if $k < @$args && $args->[$k]{t} =~ /\A(?:install|uninstall|update)\z/;
}

sub check_rake {
  my @words = @_;
  block("expansion") if grep { !$_->{lit} } @words;
  my @tasks = grep { !/\A\w+=/ } map { $_->{t} } @words;
  block("zeitwerk:check") if grep { $_ eq "zeitwerk:check" } @tasks;
  block("rake test") if !@tasks || grep { /\A(?:test|default)(?:[:\[]|\z)/ } @tasks;
}

sub ruby_script {
  my ($args, $k) = @_;
  while ($k < @$args && $args->[$k]{t} =~ /\A-(.*)\z/s) {
    my $letters = $1;
    return scalar @$args if $letters =~ /\A[^-IrCE]*e/;
    $k += $letters =~ /\A[^-IrCE]*[IrCE]\z/ ? 2 : 1;
  }
  return $k;
}

sub check_python {
  my ($args, $i) = @_;
  while (++$i < @$args && $args->[$i]{t} =~ /\A-(?:[^-m]*m(.*))?/s) {
    next unless defined $1;
    my @run = @$args[$i + 1 .. $#$args];
    unshift @run, { t => $1, lit => 1 } if $1 ne "";
    return unless @run;
    block("expansion") unless $run[0]{lit};
    my ($module, @rest) = map { $_->{t} } @run;
    block_tool($module, @rest);
    check_installer(\@run, 0, $module);
    return;
  }
}

my %EDITORS = (
  sed => qr/\A(?:-[^-efl]*[iI]|--in-place(?:=|\z))/,
  gsed => qr/\A(?:-[^-efl]*i|--in-place(?:=|\z))/,
  perl => qr/\A-[^-IMmxCdDVFeE]*i/,
  ruby => qr/\A-[^-IrCExFKWTe]*i/,
  awk => qr/\A(?:-i|--include=)?inplace\z/,
  gawk => qr/\A(?:-i|--include=)?inplace\z/,
);

sub in_place {
  my ($word, @texts) = @_;
  my $option = $EDITORS{$word} or return 0;
  if ($word eq "perl" || $word eq "ruby") {
    my ($script) = grep { $texts[$_] !~ /\A-/ } 0 .. $#texts;
    splice @texts, $script if defined $script;
  }
  return grep { $_ =~ $option } @texts;
}

1;
