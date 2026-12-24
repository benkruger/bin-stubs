use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";

my $gate = qr/\A\s*(?:(?:Testing\s*\.\s*)?ConditionTrait\s*)?\.\s*(?:disabled|enabled)\b/;
my $limit = qr/\A\s*(?:(?:Testing\s*\.\s*)?TimeLimitTrait\s*)?\.\s*timeLimit\b/;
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
    my ($owner, $open, $depth) = ($1, pos($blank), 1);
    my $i = $open;
    while ($depth && $i < length $blank) {
      my $c = substr($blank, $i++, 1);
      $depth++ if $c eq '(';
      $depth-- if $c eq ')';
    }
    my ($from, $level) = ($open, 0);
    for my $at ($open .. $i - 1) {
      my $c = substr($blank, $at, 1);
      $level++ if $c =~ /[(\[{]/;
      $level-- if $c =~ /[)\]}]/;
      next unless $level < 0 || ($level == 0 && $c eq ',');
      my $arg = substr($blank, $from, $at - $from);
      last if $arg =~ /\A\s*arguments\s*:/;
      $report->('skip', $from + $+[0]) if $arg =~ $gate;
      $report->('limit', $from + $+[0]) if $arg =~ $limit && ($owner eq 'Suite' || $arg !~ $fixed);
      $from = $at + 1;
    }
  }
  $report->('skip', $-[0]) while $blank =~ /\boverride\s+(?:\w+\s+)*func\s+(?:$hooks)/g;
  $report->('limit', $-[0]) while $blank =~ /\bTimeLimitTrait\b/g;
}
