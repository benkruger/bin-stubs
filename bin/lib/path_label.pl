use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;

sub path_label {
  my ($path, $app, $top) = @_;
  my $real = abs_path($path) // File::Spec->rel2abs($path, $app);
  1 while $real =~ s{/(?!\.\.?/)[^/]+/\.\.(?=/|\z)}{} || $real =~ s{\A/\.\.(?=/)}{} || $real =~ s{/\.(?=/|\z)}{};
  my $label = File::Spec->abs2rel($real, $app);
  $label =~ s{\A(?:\.\./)+}{} unless index("$real/", "$top/") == 0;
  return $label;
}

sub foreign {
  my ($path, $top) = @_;
  return 0 unless length($ENV{OTHER_CHECKOUTS} // "");
  my $real = abs_path($path) // return 0;
  my ($owner) = sort { length $b <=> length $a } grep { index("$real/", "$_/") == 0 } $top, split /\n/, $ENV{OTHER_CHECKOUTS};
  return defined $owner && $owner ne $top;
}

1;
