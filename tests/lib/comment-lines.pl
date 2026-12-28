use strict;
use warnings;
use IPC::Open2;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";
require "$FindBin::Bin/line-kinds.pl";
require "$FindBin::Bin/svelte-lines.pl";

sub kind_of {
  my ($path, $first) = @_;
  return 'slash' if $path =~ /\.(?:[cm]?[jt]sx?|jsonc?|rs|swift)\z/;
  return 'css' if $path =~ /\.css\z/;
  return 'svelte' if $path =~ /\.svelte\z/;
  return 'toml' if $path =~ /\.toml\z/;
  return 'yaml' if $path =~ /\.ya?ml\z/;
  return 'line' if lines_of_kind($path);
  return 'shell' if $path =~ /\.(?:sh|bash)\z/;
  return 'shell' if $first =~ /\A#!.*\b(?:ba)?sh\b/;
  return '';
}

sub start_parse {
  my ($text) = @_;
  my $pid = open2(my $out, my $in, 'shfmt', '-ln', 'bash', '--to-json');
  binmode $in;
  binmode $out;
  print $in $text;
  close $in;
  return [$pid, $out];
}

sub shell_comments {
  my ($text, $parse) = @_;
  my ($pid, $out) = @$parse;
  my $json = do { local $/; <$out> };
  close $out;
  waitpid($pid, 0);
  return ' could not be read as bash' if $? != 0;
  my @lines = split /\n/, $text, -1;
  my %found;
  while ($json =~ /"Hash":\s*\{[^{}]*?"Line":\s*(\d+)[^{}]*\}(?:,\s*"Text":\s*"((?:[^"\\]|\\.)*)")?/g) {
    my ($no, $comment) = ($1, $2 // '');
    my $source = $lines[$no - 1];
    $found{$no} = 1 unless ($no == 1 && $comment =~ /\A!/) || $source =~ /\A\s*# shellcheck source=\S+\s*\z/;
  }
  return sort { $a <=> $b } keys %found;
}

sub hash_lines {
  my ($text, $kind) = @_;
  my @found;
  my ($quote, $scalar) = ('', -1);
  my @lines = split /\n/, $text, -1;
  for my $k (0 .. $#lines) {
    my ($line, $no) = ($lines[$k], $k + 1);
    if ($scalar >= 0) {
      my ($indent) = $line =~ /\A( *)/;
      next if $line =~ /\A\s*\z/ || length($indent) > $scalar;
      $scalar = -1;
    }
    my ($i, $hit) = (0, 0);
    while ($i < length $line) {
      my $c = substr($line, $i, 1);
      if ($quote ne '') {
        if ($c eq '\\' && substr($quote, 0, 1) eq '"') {
          $i += 2;
          next;
        }
        if ($kind eq 'yaml' && $quote eq "'" && substr($line, $i, 2) eq "''") {
          $i += 2;
          next;
        }
        if (length $quote == 3) {
          if (substr($line, $i, 3) eq $quote) {
            $i += length((substr($line, $i, 5) =~ /\A(\Q$c\E+)/)[0]);
            $quote = '';
          } else {
            $i++;
          }
          next;
        }
        $quote = '' if $c eq $quote;
      } elsif ($kind eq 'toml' && ($c eq "'" || $c eq '"') && substr($line, $i, 3) eq $c x 3) {
        $quote = $c x 3;
        $i += 3;
        next;
      } elsif (($c eq "'" || $c eq '"') && ($kind ne 'yaml' || substr($line, 0, $i) =~ /(?:\A|[:,\[{-])\s*\z/)) {
        $quote = $c;
      } elsif ($c eq '#' && ($kind ne 'yaml' || substr($line, 0, $i) =~ /(?:\A|\s)\z/)) {
        $hit = 1;
        last;
      }
      $i++;
    }
    push @found, $no if $hit;
    if ($kind eq 'yaml' && $quote eq '' && $line =~ /(?::|\A\s*-)\s+(?:[&!]\S*\s+)*[|>][-+]?[0-9]?[-+]?\s*(?:#.*)?\z/) {
      my $bare = $line =~ /\A\s*-\s+(?:[&!]\S*\s+)*[|>]/;
      $scalar = length(($line =~ ($bare ? qr/\A( *)/ : qr/\A( *(?:- +)*)/))[0]);
    }
  }
  return @found;
}

my @shell;
for my $path (@ARGV) {
  open my $fh, '<', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  close $fh;
  my ($first) = split /\n/, $text, 2;
  my $kind = kind_of($path, $first);
  next if $kind eq '';
  if ($kind eq 'shell') {
    (my $rest = $text) =~ s/\A#!.*//;
    push @shell, [$path, $text] if index($rest, '#') >= 0;
    next;
  }
  my @lines = $kind eq 'slash' ? slash_lines($text, 0, $path)
    : $kind eq 'css' ? slash_lines($text, 1, $path)
    : $kind eq 'svelte' ? svelte_lines($text)
    : $kind eq 'line' ? lines_of_kind($path)->($text)
    : hash_lines($text, $kind);
  print "$path:$_\n" for @lines;
}
while (my @batch = splice @shell, 0, 8) {
  my @parses = map { start_parse($_->[1]) } @batch;
  for my $k (0 .. $#batch) {
    my ($path, $text) = @{ $batch[$k] };
    print "$path:$_\n" for shell_comments($text, $parses[$k]);
  }
}
