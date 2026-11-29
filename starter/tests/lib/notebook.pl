use strict;
use warnings;
use JSON::PP;

sub notebook_cells {
  my ($text) = @_;
  my $nb = eval { JSON::PP->new->utf8->decode($text) };
  return undef unless ref $nb eq 'HASH' && ref $nb->{cells} eq 'ARRAY';
  my @code = map { ($_->{cell_type} // '') eq 'code' } @{ $nb->{cells} };
  my ($i, $line, $cell, $key, @stack, %cells) = (0, 1, -1, '');
  my $n = length $text;
  while ($i < $n) {
    my $c = substr($text, $i, 1);
    if ($c eq "\n") {
      $line++;
    } elsif ($c eq '"') {
      my $j = $i + 1;
      $j += substr($text, $j, 1) eq '\\' ? 2 : 1 while $j < $n && substr($text, $j, 1) ne '"';
      my $string = JSON::PP->new->utf8->allow_nonref->decode(substr($text, $i, $j - $i + 1));
      if (substr($text, $j + 1) =~ /\A\s*:/) {
        $key = $string;
      } elsif (@stack == 4 && $stack[3] eq 'source' && $code[$cell]) {
        push @{ $cells{$cell} }, [$string, $line];
      } elsif (@stack == 3 && $key eq 'source' && $code[$cell]) {
        push @{ $cells{$cell} }, map { [$_, $line] } split /(?<=\n)/, $string;
      }
      $i = $j;
    } elsif ($c eq '{' || $c eq '[') {
      $cell++ if $c eq '{' && @stack == 2 && $stack[1] eq 'cells';
      push @stack, @stack == 3 && $c eq '[' ? $key : (@stack == 1 && $c eq '[' ? $key : $c);
    } elsif ($c eq '}' || $c eq ']') {
      pop @stack;
    }
    $i++;
  }
  my @found;
  for my $k (sort { $a <=> $b } keys %cells) {
    my @lines_of;
    my $source = '';
    for my $part (@{ $cells{$k} }) {
      push @lines_of, ($part->[1]) x (($part->[0] =~ tr/\n//) || 1);
      $source .= $part->[0];
    }
    push @found, [$source, \@lines_of];
  }
  return \@found;
}

1;
