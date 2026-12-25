use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;

sub path_label {
  my ($path, $app, $top) = @_;
  my $real = abs_path($path) // File::Spec->rel2abs($path, $app);
  my $label = File::Spec->abs2rel($real, $app);
  $label =~ s{\A(?:\.\./)+}{} unless index("$real/", "$top/") == 0;
  return $label;
}

1;
