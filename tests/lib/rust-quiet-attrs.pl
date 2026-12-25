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
        if ($c eq '\\') {
          $at++;
        } elsif ($c eq '"') {
          $quoted = 0;
        }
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
    my $gate = 0;
    if ($body =~ /\A\s*cfg_attr\s*\(/) {
      my ($inner, $level, @parts) = (substr($body, $+[0]), 0, '');
      for my $c (split //, $inner) {
        $level++ if $c eq '(';
        last if $c eq ')' && $level-- == 0;
        if ($c eq ',' && $level == 0) {
          push @parts, '';
        } else {
          $parts[-1] .= $c;
        }
      }
      $gate = @parts == 2 && $parts[1] =~ /\A\s*feature\s*\(\s*[\w\s,]*\)\s*\z/;
    }
    print "$path:", (substr($text, 0, $start) =~ tr/\n//) + 1, "\n" if $body =~ $quiet && !$gate;
    pos($text) = $at;
  }
  while ($text =~ /\bcfg!\s*\(([^)]*)/g) {
    my ($start, $args) = ($-[0], $1);
    $args =~ s/"[^"]*"//g;
    print "$path:", (substr($text, 0, $start) =~ tr/\n//) + 1, "\n" if $args =~ /\bcoverag[e]\w*|\bclipp[y]\b/;
  }
}
