use strict;
use warnings;
use PPI;

my ($language, $id, $points, $path) = @ARGV;
my $recorder = 'BEGIN { $ENV{BIN_HITS} ? require "$ENV{BIN_HITS}.pl" : (*Hit::x = sub { }) } ';
my %loops = map { $_ => 1 } qw(map grep sort first any all none);
my $count = 0;

open my $in, '<', "$points/$id.sh" or die "$path: $!";
my $text = do { local $/; <$in> };
open my $out, '>', "$points/$id.tsv" or die "$path: $!";
my @lines = split /\n/, $text, -1;

sub spot {
  my ($line, $kind) = @_;
  my $hit = "$id." . ++$count;
  (my $shown = $lines[$line - 1]) =~ s/^\s+|\s+$//g;
  print $out "$hit\t$path\t$line\t$kind\t$shown\n";
  return $hit;
}

sub kind_of {
  my ($block, $before) = @_;
  my $around = $block->parent;
  return 'function' if $around->isa('PPI::Statement::Sub') || $before eq 'sub';
  return 'loop' if $loops{$before};
  return 'block' unless $around->isa('PPI::Statement::Compound');
  return $around->type eq 'if' ? 'branch' : 'loop';
}

sub mark_perl {
  my ($code, $line) = @_;
  my $program = PPI::Document->new(\$code) or die "$path:$line: PPI cannot parse this Perl\n";
  my @found;
  for my $block (@{ $program->find('PPI::Structure::Block') || [] }) {
    next unless $block->schildren;
    my $before = $block->sprevious_sibling || '';
    next if ref $before && ($before->isa('PPI::Token::Cast') || $before->isa('PPI::Token::Operator'));
    next if $before =~ /^(?:print|printf|exec|system)$/ || $block->schild(0)->first_token eq '%';
    push @found, [$block, $line + $block->start->location->[0] - 1, kind_of($block, $before)];
  }
  return $code unless @found;
  for my $item (@found) {
    my ($block, @where) = @$item;
    $block->start->set_content('{Hit::x("' . spot(@where) . '");');
  }
  return $recorder . $program->serialize;
}

if ($language eq 'perl') {
  print mark_perl($text, 1);
  exit;
}

my $source = $text;
my @edits;
while (my $row = <STDIN>) {
  chomp $row;
  my ($from, $to, $line, $kind) = split /\t/, $row;
  my $first = substr $source, $from, $to - $from;
  my ($at, $length, $new) = ($from, 0, '');
  die "$path:$line: put this Perl in one pair of single quotes, or coverage cannot mark it\n" if $kind eq 'unquoted';
  if ($kind eq 'perl') {
    ($length, $new) = ($to - $from, mark_perl($first, $line));
  } else {
    my $mark = 'echo ' . spot($line, $kind) . ' >>"${BIN_HITS-/dev/null}"';
    if ($first =~ /\$\?/) {
      die "$path:$line: this opens by leaving with \$?, so nothing can record it\n" if $first =~ /^(?:return|exit)\b/;
      $at = $to;
      $at += $_->[1] for grep { $_->[0] < $to } @edits;
      $new = "\n$mark\n";
    } else {
      $new = "$mark\n";
    }
  }
  substr($text, $at, $length) = $new;
  push @edits, [$from, length($new) - $length];
}
print $text;
