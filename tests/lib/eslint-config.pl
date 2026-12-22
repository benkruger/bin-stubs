use strict;
use warnings;

my $text = do { local $/; <> };
my %packages = map { $_ => 1 } split ' ', $ENV{PACKAGES};
my $quote = qr/["\x27]/;
exit 1 if $text =~ /(?:\A|[^\w\$])$quote?linterOptions$quote?\s*:/;
my $any = qr/["\x27`]/;
exit 1 if $text =~ /(?:\A|[^\w\$])$quote?rules$quote?\s*:\s*+(?!\{)/;
exit 1 if $text =~ /(?:\A|[^\w\$.])rules$quote?\s*[,}]/;
exit 1 if $text =~ /\[\s*${any}rules$any\s*\]|\.\s*rules\b/;
while ($text =~ /\b(?:from|import|require)\s*\(?\s*(["\x27`])(.*?)\1/g) {
  exit 1 unless $packages{$2};
}
exit 1 if $text =~ /\b(?:import|require)\s*\(\s*[^"\x27`\s]/;
my $error = qr/(?:${quote}error$quote|2)/;
while ($text =~ /(?:\A|[^\w\$])$quote?rules$quote?\s*:\s*\{/g) {
  my $at = pos $text;
  my ($depth, $quoted, $entry) = (1, '', '');
  my @entries;
  while ($depth > 0 && $at < length $text) {
    my $c = substr($text, $at++, 1);
    if ($quoted ne '') {
      $quoted = '' if $c eq $quoted;
    } elsif ($c eq '"' || $c eq "'" || $c eq '`') {
      $quoted = $c;
    } elsif ($c =~ /[\[{(]/) {
      $depth++;
    } elsif ($c =~ /[\]})]/) {
      $depth--;
      last if $depth == 0;
    } elsif ($c eq ',' && $depth == 1) {
      push @entries, $entry;
      $entry = '';
      next;
    }
    $entry .= $c;
  }
  push @entries, $entry;
  for my $item (@entries) {
    next if $item =~ /\A\s*\z/;
    exit 1 unless $item =~ /\A\s*(?:$quote[^"\x27]*$quote|[\w\$\/@-]+)\s*:\s*$error\s*\z/;
  }
}
exit 0;
