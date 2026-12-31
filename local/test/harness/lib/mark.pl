use strict;
use warnings;
use FindBin;
use PPI;
require "$FindBin::Bin/mark_filters.pl";

my $jq = '"${HITS:+$HITS.}jq"';
my ($language, $id, $points, $path) = @ARGV;
my $recorder = 'BEGIN { $ENV{HITS} ? require "$ENV{HITS}.pl" : (*Hit::x = sub { }) } ';
my $once = 'hit_() { [[ "${hits_-}" == *" $1 "* ]] || { hits_+=" $1 " && echo "$1" >>"${HITS-/dev/null}"; }; }; export -f hit_' . "\n";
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
  my $filters = 0;
  for my $word (@{ $program->find('PPI::Token::HereDoc') || [] }) {
    next unless $word->terminator eq 'JQ';
    my $filter = join '', $word->heredoc;
    my $marked = mark_filter('jq', $filter, $line + $word->location->[0], \&spot);
    $filters++ if $marked ne $filter;
    $word->{_heredoc} = [$marked =~ /^.*\n/mg];
  }
  if ($filters) {
    $_->{content} =~ s/\bjq (?=-c ")/$jq / for @{ $program->find('PPI::Token::Quote::Single') || [] };
  }
  return $filters ? $program->serialize : $code unless @found;
  for my $item (@found) {
    my ($block, @where) = @$item;
    $block->start->set_content('{Hit::x("' . spot(@where) . '");');
  }
  return $recorder . $program->serialize;
}

sub mark_language {
  my ($tool, $code, $line) = @_;
  my $file = "$points/$id." . $count . ".$tool";
  open my $copy, '>', $file or die "$file: $!";
  print $copy $code;
  close $copy;
  open my $rows, '-|', 'bash', "$FindBin::Bin/mark_languages.sh", $tool, $file or die "$tool: $!";
  my ($marked, $from, $found) = ('', 0, 0);
  while (my $row = <$rows>) {
    chomp $row;
    my ($at, $kind, $new) = split /\t/, $row, 3;
    $new =~ s/\\(.)/$1 eq 'n' ? "\n" : $1/ge;
    if ($kind ne '') {
      my $hit = spot($line + (substr($code, 0, $at) =~ tr/\n//), $kind);
      $new =~ s/%s/$hit/;
      $found++;
    }
    $marked .= substr($code, $from, $at - $from) . $new;
    $from = $at;
  }
  close $rows or die "$path:$line: coverage cannot parse this $tool program\n";
  return $found ? $marked . substr($code, $from) : $code;
}

if ($language eq 'perl') {
  print mark_perl($text, 1);
  exit;
}

my $source = $text;
my (@edits, @filtered);
while (my $row = <STDIN>) {
  chomp $row;
  my ($from, $to, $line, $kind) = split /\t/, $row;
  my $first = substr $source, $from, $to - $from;
  my ($at, $length, $new) = ($from, 0, '');
  die "$path:$line: put this program in one pair of single quotes, or coverage cannot mark it\n" if $kind eq 'unquoted';
  die "$path:$line: end this heredoc with JS, PERL, PY or RB, so coverage knows its language\n" if $kind eq 'unnamed';
  if ($kind eq 'perl') {
    ($length, $new) = ($to - $from, mark_perl($first, $line));
  } elsif ($kind =~ /^(?:node|ruby|python)$/) {
    ($length, $new) = ($to - $from, mark_language($kind, $first, $line));
  } elsif ($kind eq 'awk' || $kind eq 'jq') {
    ($length, $new) = ($to - $from, eval { mark_filter($kind, $first, $line, \&spot) } // die "$path:$line: $@");
    push @filtered, $new ne $first if $kind eq 'jq';
  } elsif ($kind eq 'jqword') {
    next unless pop @filtered;
    ($length, $new) = ($to - $from, $jq);
  } else {
    my $mark = 'hit_ ' . spot($line, $kind);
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
$text =~ s/\A(#!.*\n(?:set -euo pipefail\n)?)/$1$once/ if $text =~ /\bhit_ /;
print $text;
