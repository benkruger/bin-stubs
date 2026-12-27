use strict;
use warnings;
use File::Basename qw(dirname);

our ($lib, $app, $top, %scanned, @own, @env_lock);

require "$lib/toml.pl";

@env_lock = ("uv.lock", qr/^name = "(?:python-dotenv|python-decouple|django-environ)"$/m);

my @queue = grep { m{/(?:pyproject|\.?ruff)\.toml\z} } @own;
for (my $at = $app; $at ne $top && $at ne "/";) {
  $at = dirname($at);
  push @queue, grep { -f $_ } map { "$at/$_" } qw(pyproject.toml ruff.toml .ruff.toml);
}
while (defined(my $config = shift @queue)) {
  my $real = abs_path($config) // next;
  next if $scanned{$real}++ || slurp($real) !~ /\bextend\b/;
  my $key = $real =~ m{/pyproject\.toml\z} ? "tool.ruff.extend" : "extend";
  my @entries = eval { toml_file($real) };
  for my $entry (grep { join(".", @{ $_->{path} }) eq $key } @entries) {
    my $parent = resolve(dirname($real), $entry->{value});
    named($parent);
    push @queue, $parent if -f $parent && !foreign($parent, $top);
  }
}

1;
