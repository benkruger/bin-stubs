package Hit;
use strict;
use warnings;

my %seen;

sub x {
  my ($spot) = @_;
  return if $seen{$spot}++;
  local ($!, $@, $,, $\);
  open my $to, '>>', $ENV{BIN_HITS} or return;
  print $to "$spot\n";
  close $to;
}

1;
