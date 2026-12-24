use strict;
use warnings;

my $preceders = '(,=:[!&|?{};+-*%<>~^';
my $keywords = qr/(?:^|[^\w\$.]|\.\.\.)(?:return|typeof|case|do|else|in|of|void|yield|await|try)\z/;

sub line_at {
  my ($text, $index) = @_;
  return (substr($text, 0, $index) =~ tr/\n//) + 1;
}

sub skip_quoted {
  my ($text, $start, $quote) = @_;
  my $i = $start + 1;
  while ($i < length $text) {
    my $c = substr($text, $i, 1);
    last if $c eq $quote || $c eq "\n";
    $i += $c eq '\\' ? 2 : 1;
  }
  return $i + 1;
}

sub skip_regex {
  my ($text, $start) = @_;
  my ($i, $class) = ($start + 1, 0);
  while ($i < length $text) {
    my $c = substr($text, $i, 1);
    last if $c eq "\n";
    if ($c eq '\\') {
      $i += 2;
      next;
    }
    return $i + 1 if $c eq '/' && !$class;
    $class = 1 if $c eq '[';
    $class = 0 if $c eq ']';
    $i++;
  }
  return $i;
}

sub after_condition {
  my ($blank, $i) = @_;
  my $depth = 0;
  while (--$i >= 0) {
    my $c = substr($blank, $i, 1);
    $depth += $c eq ')' ? 1 : $c eq '(' ? -1 : 0;
    last if $c eq '(' && !$depth;
  }
  my $from = $i > 32 ? $i - 32 : 0;
  return $i > 0 && substr($blank, $from, $i - $from) =~ /(?:\A|[^\w\$.])(?:if|while|for|for\s+await|with)\s*\z/;
}

sub allows_regex {
  my ($text, $i, $script) = @_;
  $i-- while $i > 0 && substr($text, $i - 1, 1) =~ /\s/;
  my $from = $i > 64 ? $i - 64 : 0;
  my $before = substr($text, $from, $i - $from);
  return 1 if $before eq '';
  return 1 if $before =~ /(?:^|[^\w\$.])try[!?]\z/;
  return after_condition($text, $i) if $script && $before =~ /\)\z/;
  return 0 if $before =~ /[\w\$)\]](?:[!?]|\+\+|--)\z/;
  return 1 if index($preceders, substr($before, -1)) >= 0;
  return $before =~ $keywords;
}

sub generic_arrow {
  my ($text, $i) = @_;
  return 0 unless substr($text, $i, 256) =~ /\A<\s*[A-Za-z_\$][\w\$]*(?:\s*,\s*[A-Za-z_\$][\w\$]*)*\s*,?\s*>\s*\(/;
  my ($j, $depth) = ($i + $+[0], 1);
  while ($j < length $text && $depth) {
    my $c = substr($text, $j++, 1);
    $depth += $c eq '(' ? 1 : $c eq ')' ? -1 : 0;
  }
  return substr($text, $j, 256) =~ /\A\s*(?::[^=]*?)?=>/;
}

sub slash_scan {
  my ($text, $block_only, $path) = @_;
  my @found;
  my @stack = ('code');
  my $i = 0;
  my $n = length $text;
  my $blank = $text;
  my $hide = sub {
    my ($from, $to) = @_;
    $to = $n if $to > $n;
    (substr($blank, $from, $to - $from)) =~ tr/\n/ /c if $to > $from;
  };
  my $rust = $path =~ /\.rs\z/;
  my $swift = $path =~ /\.swift\z/;
  my $script = $path =~ /\.(?:[cm]?[jt]sx?|svelte)\z/;
  my $jsx = $path =~ /\.(?:[cm]?jsx?|tsx)\z/;
  my $manifest = $path =~ /(?:\A|\/)Package(?:\@swift-[0-9.]+)?\.swift\z/;
  if ($text =~ /\A#!/ || ($manifest && $text =~ /\A\/\/ swift-tools-version:/)) {
    $i = index($text, "\n");
    $i = $n if $i < 0;
    $hide->(0, $i);
  }
  while ($i < $n) {
    my $c = substr($text, $i, 1);
    my $d = substr($text, $i + 1, 1);
    if ($stack[-1] eq 'template') {
      if ($c eq '\\') {
        $hide->($i, $i + 2);
        $i += 2;
      } elsif ($c eq '`') {
        pop @stack;
        $i++;
      } elsif ($c eq '$' && $d eq '{') {
        push @stack, 'code';
        $i += 2;
      } else {
        $hide->($i, $i + 1);
        $i++;
      }
      next;
    }
    if ($stack[-1] eq 'swiftstr') {
      if ($c eq '\\' && $d eq '(') {
        push @stack, 'interp';
        $i += 2;
      } elsif ($c eq '\\') {
        $hide->($i, $i + 2);
        $i += 2;
      } else {
        if ($c eq '"' || $c eq "\n") {
          pop @stack;
        } else {
          $hide->($i, $i + 1);
        }
        $i++;
      }
      next;
    }
    if ($stack[-1] eq 'interp' && ($c eq '(' || $c eq ')')) {
      if ($c eq '(') {
        push @stack, 'interp';
      } else {
        pop @stack;
      }
      $i++;
      next;
    }
    if ($stack[-1] eq 'jsxtext') {
      if ($c eq '{') {
        push @stack, 'code';
        $i++;
      } elsif ($c eq '<' && $d eq '/') {
        push @stack, 'jsxclose';
        $i += 2;
      } elsif ($c eq '<') {
        push @stack, 'jsxopen';
        $i++;
      } else {
        $hide->($i, $i + 1);
        $i++;
      }
      next;
    }
    if ($stack[-1] eq 'jsxclose') {
      splice @stack, -2 if $c eq '>';
      $i++;
      next;
    }
    if ($stack[-1] eq 'types' && $c =~ /[<>]/) {
      if ($c eq '<') {
        push @stack, 'types';
      } elsif (substr($text, $i - 1, 1) ne '=') {
        pop @stack;
      }
      $i++;
      next;
    }
    if ($stack[-1] eq 'jsxopen' && !($c eq '/' && $d =~ m{[/*]})) {
      if ($c eq '"' || $c eq "'") {
        my $end = index($text, $c, $i + 1);
        $end = $n if $end < 0;
        $hide->($i + 1, $end);
        $i = $end + 1;
      } elsif ($c eq '{') {
        push @stack, 'code';
        $i++;
      } elsif ($c eq '/' && $d eq '>') {
        pop @stack;
        $i += 2;
      } elsif ($c eq '<') {
        push @stack, 'types';
        $i++;
      } elsif ($c eq '>') {
        $stack[-1] = 'jsxtext';
        $i++;
      } else {
        $i++;
      }
      next;
    }
    if ($jsx && $c eq '<' && allows_regex($blank, $i, $script)
      && substr($text, $i, 64) =~ /\A<(?:>|[A-Za-z][\w.:-]*(?:\/?>|<|\s+(?!extends\b)))/
      && substr($text, $i, 64) !~ /\A<\s*(?:const\s+)?[A-Za-z_\$][\w\$]*\s*(?:[,=]|extends\b)/
      && !generic_arrow($text, $i)) {
      push @stack, 'jsxopen';
      $i++;
    } elsif ($c eq '/' && $d eq '*') {
      push @found, line_at($text, $i);
      my $end = index($text, '*/', $i + 2);
      $end = $end < 0 ? $n : $end + 2;
      $hide->($i, $end);
      $i = $end;
    } elsif (!$block_only && $c eq '/' && $d eq '/') {
      push @found, line_at($text, $i);
      my $end = index($text, "\n", $i);
      $end = $n if $end < 0;
      $hide->($i, $end);
      $i = $end;
    } elsif (!$block_only && !$rust && $c eq '/' && allows_regex($blank, $i, $script)) {
      my $end = skip_regex($text, $i);
      $hide->($i + 1, substr($text, $end - 1, 1) eq '/' ? $end - 1 : $end);
      $i = $end;
    } elsif ($rust && $c =~ /[bcr]/ && ($i == 0 || substr($text, $i - 1, 1) !~ /\w/)
      && substr($text, $i, 260) =~ /\A[bc]?r(#*)"/) {
      my ($close, $open) = ('"' . $1, length $&);
      my $end = index($text, $close, $i + $open);
      $end = $end < 0 ? $n : $end + length $close;
      $hide->($i + $open, $end - length $close);
      $i = $end;
    } elsif ($swift && $c eq '#' && substr($text, $i, 260) =~ /\A(#+)("(?:"")?|\/)/) {
      my ($close, $open) = ($2 . $1, length $&);
      my $end = index($text, $close, $i + $open);
      $end = $end < 0 ? $n : $end + length $close;
      $hide->($i + $open, $end - length $close);
      $i = $end;
    } elsif ($rust && $c eq "'") {
      my $rest = substr($text, $i, 16);
      my $size = $rest =~ /\A'(?:\\(?:u\{[0-9a-fA-F]{1,6}\}|x[0-9a-fA-F]{2}|.)|[^\\'\n])'/ ? length $& : 1;
      $hide->($i + 1, $i + $size - 1) if $size > 1;
      $i += $size;
    } elsif ($swift && substr($text, $i, 3) eq '"""') {
      my $j = $i + 3;
      $j += substr($text, $j, 1) eq '\\' ? 2 : 1 while $j < $n && substr($text, $j, 3) ne '"""';
      $hide->($i + 3, $j);
      $i = $j < $n ? $j + 3 : $n;
    } elsif ($rust && $c eq '"') {
      my $j = $i + 1;
      while ($j < $n && substr($text, $j, 1) ne '"') {
        $j += substr($text, $j, 1) eq '\\' ? 2 : 1;
      }
      $hide->($i + 1, $j);
      $i = $j + 1;
    } elsif ($swift && $c eq '"') {
      push @stack, 'swiftstr';
      $i++;
    } elsif ($c eq "'" || $c eq '"') {
      my $end = skip_quoted($text, $i, $c);
      $hide->($i + 1, $end - 1);
      $i = $end;
    } elsif (!$block_only && $c eq '`') {
      push @stack, 'template';
      $i++;
    } elsif (!$block_only && $c eq '{') {
      push @stack, 'code';
      $i++;
    } elsif (!$block_only && $c eq '}' && @stack > 1) {
      pop @stack;
      $i++;
    } else {
      $i++;
    }
  }
  return (\@found, $blank);
}

sub slash_lines {
  my ($found) = slash_scan(@_);
  return @$found;
}

1;
