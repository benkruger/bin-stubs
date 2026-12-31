use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";

my $gate = qr/\A\s*\.\s*(?:disabled|enabled)\b/;
my $limit = qr/\A\s*\.\s*timeLimit\b/;
my $hooks = qr/invokeTest\b|perform\s*\([^)]*\bXCTestRun\b|record\s*\([^)]*\bXCTIssue\b/;
my $fixed =qr/\A\s*\.\s*timeLimit\s*\(\s*\.\s*minutes\s*\(\s*[1-9][0-9_]*\s*\)\s*\)\s*\z/;

for my $path (@ARGV) {
  open my $fh, '<', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  my (undef, $blank) = slash_scan($text, 0, $path);
  my %seen;
  my $report = sub {
    my ($kind, $at) = @_;
    my $line = line_at($blank, $at);
    print "$kind $path:$line\n" unless $seen{"$kind $line"}++;
  };
  while ($blank =~ /@(Test|Suite)\s*\(/g) {
    my $owner = $1;
    for my $part (split_args($blank, $+[0])) {
      my ($from, $size) = @$part;
      my $arg = substr($blank, $from, $size);
      last if $arg =~ /\A\s*arguments\s*:/;
      $report->('skip', $from + $+[0]) if $arg =~ $gate;
      $report->('limit', $from + $+[0]) if $arg =~ $limit && ($owner eq 'Suite' || $arg !~ $fixed);
    }
  }
  $report->('skip', $-[0]) while $blank =~ /\boverride\s+(?:\w+\s+)*func\s+(?:$hooks)/g;
  $report->('limit', $-[0]) while $blank =~ /\bTimeLimitTrait\b/g;
}
