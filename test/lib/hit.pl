package Hit;
use strict;
use warnings;

my %seen;

sub x {
  my ($spot) = @_;
  return if $seen{$spot}++;
  local ($!, $@, $,, $\);
  open my $to, '>>', $ENV{HITS} or die "$ENV{HITS}: $!";
  print $to "$spot\n";
  close $to;
}

1;
