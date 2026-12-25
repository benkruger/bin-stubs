use strict;
use warnings;
use Digest::SHA;

my $list = 'tests/copy-list';
my $again = 'prime this repo again';

if (!-f $list) {
  print "$list: missing; $again\n" unless -x 'bin/copy-list';
  exit 0;
}

open my $fh, '<', $list or die "$list: $!";
my $first = <$fh>;
print "$list: its first line names no bin-stubs commit; $again\n"
  unless defined $first && $first =~ /\Abin-stubs [0-9a-f]{12}(?: changed)?\n\z/;
my %listed;
while (my $line = <$fh>) {
  chomp $line;
  my ($sum, $mode, $group, $path, $source) = split /\t/, $line, -1;
  if (!defined $source || $sum !~ /\A[0-9a-f]{64}\z/ || $mode !~ /\A[x-]\z/ || !length $path) {
    print "$list: line $. is not a line bin-stubs wrote; $again\n";
    next;
  }
  $listed{$path} = 1;
  if (!-f $path) {
    print "$path: missing; $again\n";
  } elsif (Digest::SHA->new(256)->addfile($path)->hexdigest ne $sum) {
    print "$path: differs from the copy bin-stubs shipped; $again\n";
  } elsif ($mode eq 'x' && !-x $path) {
    print "$path: not executable; $again\n";
  }
}
close $fh;
print "$list: names no file; $again\n" unless %listed;

open my $git, '-|', qw(git ls-files -z --cached --others --exclude-standard) or die "git: $!";
local $/ = "\0";
my %held;
while (my $path = <$git>) {
  chomp $path;
  $held{ lc $path } = 1;
  next unless $path =~ m{\Abin/_[^/]+/} && -f $path;
  print "$path: not in $list; bin/_<language>/ holds only bin-stubs's files\n" unless $listed{$path};
}
close $git or die "git ls-files failed\n";
print "$_: git ignores it, so a clone would lack it; narrow the .gitignore line that covers it\n"
  for grep { -f && !$held{ lc $_ } } sort $list, keys %listed;
