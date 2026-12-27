use strict;
use warnings;
use File::Basename qw(dirname);
use JSON::PP;
use Text::ParseWords qw(quotewords);

our ($app, $top, $packages, $loads_env, @own);

for (my $at = abs_path($packages) // $app; ; $at = dirname($at)) {
  my $lock = "$at/package-lock.json";
  if (-f $lock) {
    note($lock);
    my $entries = JSON::PP->new->decode(slurp($lock))->{packages};
    for my $key (keys %$entries) {
      note(resolve($at, $key)) if length $key && $key !~ m{(?:\A|/)node_modules/};
      note(resolve($at, $entries->{$key}{resolved})) if $entries->{$key}{link};
    }
    last;
  }
  last if $at eq $top || $at eq "/";
}

my $data = eval { JSON::PP->new->decode(slurp("$app/package.json")) };
my ($scripts, @lists) = map { ref $data->{$_} eq "HASH" ? $data->{$_} : {} } qw(scripts dependencies devDependencies);
for my $script (grep { defined && !ref } values %$scripts) {
  my @words = quotewords("[\\s;&|()]+", 0, $script);
  for my $i (0 .. $#words) {
    next unless ($words[$i] // "") =~ /(?:\A|=)--env-file(?:-if-exists)?(?:=(.+))?\z/s;
    named(resolve($app, $1 // $words[$i + 1]));
  }
}
$loads_env = grep { m{\A(?:vite|vitest|next|nuxt|astro|react-scripts|env-cmd|dotenv(?:-\w+)?|\@dotenvx/dotenvx)\z} } map { keys %$_ } @lists;
$loads_env ||= grep { /\.[cm]?[jt]sx?\z/ && slurp($_) =~ /\bloadEnvFile\s*\(/ } @own;

1;
