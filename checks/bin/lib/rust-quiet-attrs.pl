use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";

my $quiet = qr/$ENV{ATTRS}/;
for my $path (@ARGV) {
  open my $fh, '<', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  close $fh;
  my (undef, $blank) = slash_scan($text, 0, $path);
  while ($blank =~ /#!?\s*\[((?:[^\[\]]++|\[(?1)\])*+)\]/g) {
    my ($start, $body) = ($-[0], $1);
    $body =~ s/\.\s*(?:r#)?(?:allow|expect)\b//g;
    print "$path:", line_at($text, $start), "\n" if $body =~ $quiet;
  }
  while ($blank =~ /\bcfg!\s*\(([^)]*)/g) {
    my ($start, $args) = ($-[0], $1);
    print "$path:", line_at($text, $start), "\n" if $args =~ /\bcoverag[e]\w*|\bclipp[y]\b/;
  }
}
