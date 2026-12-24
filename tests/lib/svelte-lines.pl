use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";
require "$FindBin::Bin/line-kinds.pl";

my $attributes = qr/(?:"[^"]*"|'[^']*'|\{[^{}]*\}|[^>"'{])*/;

sub markup_lines {
  my ($text) = @_;
  my @found;
  my @stack = ('text');
  my ($i, $n) = (0, length $text);
  while ($i < $n) {
    my $state = $stack[-1];
    my $c = substr($text, $i, 1);
    my $pair = substr($text, $i, 2);
    my $spaced = $i > 0 && substr($text, $i - 1, 1) =~ /\s/;
    if ($state eq 'template') {
      if ($pair eq '${') {
        push @stack, 'code';
        $i += 2;
        next;
      }
      pop @stack if $c eq '`';
      $i += $c eq '\\' ? 2 : 1;
    } elsif (($state eq 'code' || ($state eq 'tag' && $spaced)) && ($pair eq '//' || $pair eq '/*')) {
      push @found, line_at($text, $i);
      my $end = $pair eq '//' ? index($text, "\n", $i) : index($text, '*/', $i + 2);
      $i = $end < 0 ? $n : $pair eq '//' ? $end : $end + 2;
    } elsif ($c eq '{') {
      push @stack, 'code';
      $i += substr($text, $i) =~ /\A\{\s*\/(?=[a-z])/ ? $+[0] : 1;
    } elsif ($state eq 'code') {
      if ($c eq '"' || $c eq "'") {
        $i = skip_quoted($text, $i, $c);
      } elsif ($c eq '/' && allows_regex($text, $i, 1)) {
        $i = skip_regex($text, $i);
      } else {
        push @stack, 'template' if $c eq '`';
        pop @stack if $c eq '}';
        $i++;
      }
    } elsif ($state eq 'text') {
      push @stack, 'tag' if $pair =~ /\A<[A-Za-z\/]/;
      $i++;
    } elsif ($state eq 'tag') {
      push @stack, $c if $c eq '"' || $c eq "'";
      pop @stack if $c eq '>';
      $i++;
    } else {
      pop @stack if $c eq $state;
      $i++;
    }
  }
  return @found;
}

sub svelte_lines {
  my ($text) = @_;
  my @found;
  my $markup = '';
  my $keep = sub { (my $gap = $_[0]) =~ tr/\n/ /c; return $gap };
  while ($text =~ /\G(.*?)(?:(<!--.*?(?:-->|\z))|(<(script|style)(?=[\s\/>])$attributes>)(.*?)(<\/\4\s*>|\z)|\z)/gs) {
    my ($before, $comment, $open, $tag, $body, $close) = ($1, $2, $3, $4, $5, $6);
    $markup .= $before;
    my $at = $markup =~ tr/\n//;
    if (defined $comment) {
      push @found, $at + 1;
      $markup .= $keep->($comment);
    } elsif (defined $open) {
      my $offset = $at + ($open =~ tr/\n//);
      my @lines = $open =~ /\A<style(?=\s)[^>]*\blang\s*=\s*["']?(?:scss|less)\b/ ? sheet_lines($body)
        : slash_lines($body, $tag eq 'style', "$tag.ts");
      push @found, map { $_ + $offset } @lines;
      $markup .= $keep->($open . $body . $close);
    } else {
      last;
    }
  }
  my %seen;
  return sort { $a <=> $b } grep { !$seen{$_}++ } @found, markup_lines($markup);
}

1;
