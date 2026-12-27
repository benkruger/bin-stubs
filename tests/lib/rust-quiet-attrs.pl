use strict;
use warnings;

my $quiet = qr/$ENV{ATTRS}/;
for my $path (@ARGV) {
  open my $fh, '<', $path or next;
  my $text = do { local $/; <$fh> };
  close $fh;
  while ($text =~ /#!?\s*\[/g) {
    my ($start, $at, $depth, $quoted, $body) = ($-[0], pos $text, 1, 0, '');
    while ($depth > 0 && $at < length $text) {
      my $c = substr($text, $at++, 1);
      if ($quoted) {
        $quoted = 0 if $c eq '"';
        next;
      }
      if ($c eq '"') {
        $quoted = 1;
        next;
      }
      $depth++ if $c eq '[';
      $depth-- if $c eq ']';
      $body .= $c;
    }
    $body =~ s/\.\s*(?:r#)?(?:allow|expect)\b//g;
    print "$path:", (substr($text, 0, $start) =~ tr/\n//) + 1, "\n" if $body =~ $quiet;
    pos($text) = $at;
  }
  while ($text =~ /\bcfg!\s*\(([^)]*)/g) {
    my ($start, $args) = ($-[0], $1);
    $args =~ s/"[^"]*"//g;
    print "$path:", (substr($text, 0, $start) =~ tr/\n//) + 1, "\n" if $args =~ /\bcoverag[e]\w*|\bclipp[y]\b/;
  }
}
