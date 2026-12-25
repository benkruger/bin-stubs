use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/../../bin/lib/toml.pl";

my ($levels, $file) = @ARGV;
my @entries = eval { toml_file($file) };
if ($@) {
  print "$file: could not be read as TOML ($@)" =~ s/\n\)\z/)/r, "\n";
  exit;
}
for my $entry (@entries) {
  my @path = @{ $entry->{path} };
  shift @path if @path && $path[0] eq 'workspace';
  next unless @path > 1 && shift(@path) eq 'lints';
  my ($type, $value) = @$entry{qw(type value)};
  next if $type eq 'table';
  next if @path == 1 && $path[0] eq 'workspace' && $value eq 'true';
  my (undef, $lint, $key, @rest) = @path;
  next if defined $key && ($key eq 'check-cfg' || ($key eq 'priority' && $type eq 'integer'));
  next if defined $lint && !@rest && (!defined $key || $key eq 'level') && $type eq 'string'
    && index(" $levels ", " $value ") >= 0;
  print "$file:$entry->{line}: a lint level other than warn, deny or forbid\n";
}
