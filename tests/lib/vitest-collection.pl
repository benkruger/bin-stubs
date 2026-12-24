use strict;
use warnings;
use FindBin;
use File::Spec;
require "$FindBin::Bin/slash-lex.pl";

sub belongs_elsewhere {
  my ($text, $blank, $at) = @_;
  my $depth = 0;
  while (--$at >= 0) {
    my $c = substr($blank, $at, 1);
    $depth++ if $c =~ /[\])}]/;
    next unless $c =~ /[\[({]/;
    next if $depth-- > 0;
    $depth = 0;
    my $before = substr($blank, 0, $at);
    $before =~ s/(?:\b(?:new|await)\s+)?[\w\$.]+\s*\z// if $c eq '(';
    return 1 if $before =~ /[{,]\s*(["\x27]?)([\w\$ -]+)\1\s*:\s*\z/
      && substr($text, $-[2], $+[2] - $-[2]) !~ /\A(?:projects|workspace)\s*\z/;
  }
  return 0;
}

my $keys = qr/$ENV{KEYS}/;
my @queue = @ARGV;
my %seen;
while (defined(my $path = shift @queue)) {
  next if $seen{$path}++;
  open my $fh, '<', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  close $fh;
  my (undef, $blank) = slash_scan($text, 0, $path);
  my $line_of = sub { (substr($text, 0, $_[0]) =~ tr/\n//) + 1 };
  my $dir = $path =~ m{\A(.*)/} ? $1 : '.';
  while ($blank =~ /\b(?:from|import)\s*\(?\s*(["\x27])/g) {
    my ($spec) = substr($text, $+[0]) =~ /\A(\.\.?\/[^"\x27]+)/ or next;
    for my $try ("$dir/$spec", map { "$dir/$spec.$_" } qw(ts mts cts js mjs cjs)) {
      if (-f $try) {
        push @queue, File::Spec->canonpath($try);
        last;
      }
    }
  }
  while ($text =~ /(?<![\w\$.])(?:"test"|\x27test\x27|test)(?=\s*[:,}])/g) {
    my ($at, $end) = ($-[0], $+[0]);
    my $quoted = substr($text, $at, 1) =~ /["\x27]/;
    next if !$quoted && substr($blank, $at, $end - $at) ne 'test';
    next if $quoted && substr($blank, $at + 1, 4) ne '    ';
    next unless substr($blank, 0, $at) =~ /[{,]\s*\z/;
    next if belongs_elsewhere($text, $blank, $at);
    my $rest = substr($blank, $end);
    unless ($rest =~ /\A\s*:\s*\{/) {
      print "$path:", $line_of->($at), "\n";
      next;
    }
    my ($i, $depth) = ($end + $+[0], 0);
    while ($i < length $blank) {
      my $c = substr($blank, $i, 1);
      last if $depth == 0 && $c eq '}';
      $depth++ if $c =~ /[\[{(]/;
      $depth-- if $c =~ /[\]})]/;
      if ($depth == 0 && substr($blank, 0, $i) =~ /[{,]\s*\z/
        && (substr($text, $i, 64) =~ /\A["\x27]?(?:$keys)["\x27]?\s*:/ || substr($blank, $i, 3) eq '...')) {
        print "$path:", $line_of->($i), "\n";
      }
      $i++;
    }
  }
}
