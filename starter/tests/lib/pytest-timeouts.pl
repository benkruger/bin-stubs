use strict;
use warnings;

sub decorates_def {
  my ($rest) = @_;
  return 0 unless $rest =~ s/\A[ \t]*\n//;
  while ($rest =~ /\A\s*@/) {
    my ($i, $depth) = (0, 0);
    while ($i < length $rest) {
      my $c = substr($rest, $i++, 1);
      $depth++ if $c =~ /[(\[{]/;
      $depth-- if $c =~ /[)\]}]/;
      last if $c eq "\n" && $depth <= 0;
    }
    $rest = substr($rest, $i);
  }
  return $rest =~ /\A\s*(?:async\s+)?def\b/;
}

for my $path (@ARGV) {
  open my $fh, '<', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  close $fh;
  my @names = ('mark');
  while ($text =~ /\bfrom\s+pytest\s+import\s+(\([^)]*\)|[^\n]*)/g) {
    my $list = $1;
    push @names, $1 while $list =~ /\bmark\s+as\s+(\w+)/g;
  }
  push @names, $1 while $text =~ /^[ \t]*(\w+)[ \t]*=[ \t]*(?:\w+[ \t]*\.[ \t]*)*mark[ \t]*$/mg;
  my $marks = join '|', map { quotemeta } @names;
  while ($text =~ /\b(?:$marks)\s*\.\s*timeout\b/g) {
    my ($start, $at) = ($-[0], $+[0]);
    my $begin = rindex($text, "\n", $start) + 1;
    my $prefix = substr($text, $begin, $start - $begin);
    my ($arg, $rest) = ('', substr($text, $at));
    if ($rest =~ /\A\s*\(/) {
      my $open = $at + $+[0];
      my ($depth, $i) = (1, $open);
      while ($depth && $i < length $text) {
        my $c = substr($text, $i++, 1);
        $depth += $c eq '(' ? 1 : $c eq ')' ? -1 : 0;
      }
      ($arg, $rest) = (substr($text, $open, $i - 1 - $open), substr($text, $i));
    }
    my $plain = $arg =~ /\A\s*[0-9][0-9_]*\s*\z/;
    next if $plain && $prefix =~ /\A\s*@\s*(?:\w+\s*\.\s*)*\z/ && decorates_def($rest);
    next if $plain && substr($text, 0, $start) =~ /\bmarks\s*=\s*(?:\[[^\[\]]*)?(?:\w+\s*\.\s*)*\z/;
    print "$path:", (substr($text, 0, $start) =~ tr/\n//) + 1, "\n";
  }
}
