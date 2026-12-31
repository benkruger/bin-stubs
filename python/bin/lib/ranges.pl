use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/toml.pl";

my ($file, $lock) = @ARGV;
my %held = map { $_ => 1 } split /\n/, $ENV{HELD} // '';

sub plain {
  my ($name) = @_;
  return lc($name) =~ s/[-_.]+/-/gr;
}

sub ranges {
  my @rows;
  for my $entry (toml_file($file)) {
    my $table = join '.', @{ $entry->{path} };
    next unless $entry->{type} eq 'string' && $table =~ /\.\[\]\z/;
    next unless $table =~ /\A(?:project\.(?:optional-)?dependencies|dependency-groups)\./;
    next unless $entry->{value} =~ /\A\s*([A-Za-z0-9][\w.-]*)\s*(\[[^\]]*\])?\s*\(?([^;@]*)(;.*)?\z/;
    my ($name, $range, $start, $end) = ($1, $3, $1 . ($2 // ''), $4 // '');
    next if $held{$name} || $range !~ /~=|==|</;
    push @rows, { line => $entry->{line}, name => plain($name), range => $entry->{value}, start => $start, end => $end };
  }
  return @rows;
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
  return map { $_ => $newest{$_}{ (sort keys %{ $newest{$_} })[0] } } keys %newest;
}

my %version = defined $lock ? locked() : ();
my @rows = ranges();
open my $in, '<', $file or die "$file: $!\n";
my @lines = <$in>;
for my $row (@rows) {
  my $to = $row->{start} . (defined $lock ? ">=$version{ $row->{name} }" : '') . $row->{end};
  $lines[$row->{line} - 1] =~ s/(["'])\Q$row->{range}\E\1/$1$to$1/;
}
print @lines;
