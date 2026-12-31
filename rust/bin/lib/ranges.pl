use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/toml.pl";

my ($file, $lock) = @ARGV;
my %held = map { $_ => 1 } split /\n/, $ENV{HELD} // '';

sub reaches {
  my ($range, $version) = @_;
  my @want = split /\./, $range;
  my @have = split /\./, $version;
  for my $part (0 .. $#want) {
    return $want[$part] == $have[$part] if $want[$part] > 0;
    return 0 if $have[$part] > 0;
  }
  return 1;
}

sub ranges {
  my %crate;
  for my $entry (toml_file($file)) {
    my @path = @{ $entry->{path} };
    shift @path if $path[0] eq 'workspace';
    splice @path, 0, 2 if @path && $path[0] eq 'target';
    next unless @path > 1 && $path[0] =~ /\A(?:dev-|build-)?dependencies\z/;
    my $table = join "\0", @{ $entry->{path} }[0 .. @{ $entry->{path} } - @path + 1];
    my $crate = $crate{$table} //= { name => $path[1] };
    my $field = $path[2] // 'version';
    $crate->{$field} = $entry->{value} if $entry->{type} eq 'string';
    $crate->{line} = $entry->{line} if $field eq 'version';
  }
  my @found = grep { defined $_->{version} && !defined $_->{path} && !defined $_->{git} } values %crate;
  $_->{name} = $_->{package} // $_->{name} for @found;
  return grep { !$held{ $_->{name} } } @found;
}

sub locked {
  my (%newest, $name);
  for my $entry (toml_file($lock)) {
    my $path = join '.', @{ $entry->{path} };
    $name = $entry->{value} if $path eq 'package.name';
    next unless $path eq 'package.version';
    my $rank = join '.', map { sprintf '%09d', $_ } $entry->{value} =~ /\d+/g;
    $newest{$name}{$rank} = $entry->{value};
  }
  return map { $_ => $newest{$_}{ (sort keys %{ $newest{$_} })[-1] } } keys %newest;
}

my %version = defined $lock ? locked() : ();
my @crates = ranges();
open my $in, '<', $file or die "$file: $!\n";
my @lines = <$in>;
for my $crate (@crates) {
  my $range = $crate->{version};
  my $to = '*';
  if (defined $lock) {
    my $version = $version{ $crate->{name} };
    $to = $range =~ /\A[\s^]*([0-9.]+)\s*\z/ && reaches($1, $version) ? $range : $version =~ s/\+.*//r;
  }
  $lines[$crate->{line} - 1] =~ s/(["'])\Q$range\E\1/$1$to$1/;
}
print @lines;
