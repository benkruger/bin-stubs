use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";

my $path = $ARGV[0];
my $text = do { local $/; <> };
my (undef, $blank) = slash_scan($text, 0, $path);
my %packages = map { $_ => 1 } split ' ', $ENV{PACKAGES};
my $quote = qr/["\x27]/;
exit 1 if $text =~ /(?:\A|[^\w\$])$quote?linterOptions$quote?\s*:/;
exit 1 if $text =~ /(?:\A|[^\w\$])$quote?rules$quote?\s*:\s*+(?!\{)/;
while ($text =~ /\b(?:from|import|require)\s*\(?\s*(["\x27`])(.*?)\1/g) {
  exit 1 unless $packages{$2};
}
exit 1 if $text =~ /\b(?:import|require)\s*\(\s*[^"\x27`\s]/;
my $error = qr/(?:${quote}error$quote|2)/;
while ($text =~ /(?:\A|[^\w\$])$quote?rules$quote?\s*:\s*\{/g) {
  for my $entry (split_args($blank, $+[0])) {
    my $item = substr($text, $entry->[0], $entry->[1]);
    next if $item =~ /\A\s*\z/;
    exit 1 unless $item =~ /\A\s*(?:$quote[^"\x27]*$quote|[\w\$\/@-]+)\s*:\s*$error\s*\z/;
  }
}
