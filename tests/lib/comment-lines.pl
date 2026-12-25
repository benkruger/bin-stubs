use strict;
use warnings;
use IPC::Open2;
use FindBin;
require "$FindBin::Bin/notebook.pl";
require "$FindBin::Bin/slash-lex.pl";
require "$FindBin::Bin/line-kinds.pl";
require "$FindBin::Bin/svelte-lines.pl";

sub notebook_lines {
  my $cells = notebook_cells($_[0]);
  return ' could not be read as a notebook' unless $cells;
  my @found;
  for my $cell (@$cells) {
    my ($source, $lines_of) = @$cell;
    push @found, map { $lines_of->[$_ - 1] // $lines_of->[-1] } hash_lines($source, 'python');
  }
  return @found;
}

sub kind_of {
  my ($path, $first) = @_;
  return 'notebook' if $path =~ /\.ipynb\z/;
  return 'slash' if $path =~ /\.(?:[cm]?[jt]sx?|jsonc?|rs|swift)\z/;
  return 'css' if $path =~ /\.css\z/;
  return 'svelte' if $path =~ /\.svelte\z/;
  return 'python' if $path =~ /\.pyi?\z/;
  return 'toml' if $path =~ /\.toml\z/;
  return 'yaml' if $path =~ /\.ya?ml\z/;
  return 'line' if lines_of_kind($path);
  return 'shell' if $path =~ /\.(?:sh|bash)\z/;
  return 'python' if $first =~ /\A#!.*\bpython/;
  return 'shell' if $first =~ /\A#!.*\b(?:ba|z)?sh\b/;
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
  return ' could not be read as bash' if $? != 0 || !defined $json || $json eq '';
  my @lines = split /\n/, $text, -1;
  my %found;
  while ($json =~ /"Hash":\s*\{[^{}]*?"Line":\s*(\d+)[^{}]*\}(?:,\s*"Text":\s*"((?:[^"\\]|\\.)*)")?/g) {
    my ($no, $comment) = ($1, $2 // '');
    my $source = $lines[$no - 1] // '';
    $found{$no} = 1 unless ($no == 1 && $comment =~ /\A!/) || $source =~ /\A\s*# shellcheck source=\S+\s*\z/;
  }
  return sort { $a <=> $b } keys %found;
}

sub hash_comment_at {
  my ($kind, $line, $i) = @_;
  return 1 if $i == 0;
  my $prev = substr($line, $i - 1, 1);
  return $prev =~ /[\s;|&(]/ if $kind eq 'shell';
  return $prev =~ /\s/ if $kind eq 'yaml';
  return 1;
}

sub hash_lines {
  my ($text, $kind) = @_;
  my @found;
  my ($quote, $heredoc, $scalar) = ('', '', -1);
  my (@outer, @depth, @closer, @paren, @arith, $let);
  my $enter = sub {
    push @outer, $quote;
    push @depth, 0;
    push @closer, $_[0];
    push @paren, 0;
    $quote = '';
  };
  my $leave = sub {
    pop @depth;
    pop @closer;
    pop @paren;
    $quote = pop @outer;
  };
  my $fprefix = qr/(?:\A|\W)(?:[rR]?[fFtT]|[fFtT][rR])\z/;
  my @lines = split /\n/, $text, -1;
  for my $k (0 .. $#lines) {
    my ($line, $no) = ($lines[$k], $k + 1);
    if ($heredoc ne '') {
      $heredoc = '' if $line =~ /\A\s*\Q$heredoc\E\s*\z/;
      next;
    }
    if ($scalar >= 0) {
      my ($indent) = $line =~ /\A( *)/;
      next if $line =~ /\A\s*\z/ || length($indent) > $scalar;
      $scalar = -1;
    }
    next if $no == 1 && $line =~ /\A#!/;
    next if $kind eq 'shell' && $quote eq '' && $line =~ /\A\s*# shellcheck source=\S+\s*\z/;
    my ($i, $hit, $opens) = (0, 0, '');
    $let = 0;
    while ($i < length $line) {
      my $c = substr($line, $i, 1);
      if ($quote eq 'spec') {
        if ($c eq '{') {
          $enter->('}');
        } elsif ($c eq '}') {
          $leave->();
        }
        $i++;
        next;
      }
      if ($quote ne '') {
        my $single = $quote =~ /\Af?'(?:'')?\z/;
        if ($c eq '\\' && (!$single || $kind eq 'python')) {
          $i += 2;
          next;
        }
        if ($kind eq 'yaml' && $quote eq "'" && substr($line, $i, 2) eq "''") {
          $i += 2;
          next;
        }
        if ($quote =~ /\Af/ && substr($line, $i, 2) eq '{{') {
          $i += 2;
          next;
        }
        if ($quote =~ /\Af/ && $c eq '{') {
          $enter->('}');
          $i++;
          next;
        }
        if ($quote =~ /\Af?("""|''')\z/) {
          if (substr($line, $i, 3) eq $1) {
            $i += $kind eq 'toml' ? length((substr($line, $i, 5) =~ /\A(\Q$c\E+)/)[0]) : 3;
            $quote = '';
          } else {
            $i++;
          }
          next;
        }
        if ($kind eq 'shell' && $quote eq '"' && substr($line, $i, 3) eq '$((') {
          $i += 3;
          next;
        }
        if ($kind eq 'shell' && $quote eq '"' && substr($line, $i, 2) eq '$(') {
          $enter->(')');
          $i += 2;
          next;
        }
        $quote = '' if $c eq substr($quote, -1);
      } elsif ($c eq '\\') {
        $i += 2;
        next;
      } elsif ($kind eq 'shell' && substr($line, $i) =~ /\A(\$?\(\(|\$\[|\$\{)/) {
        push @arith, [$1 eq '$[' ? ']' : $1 eq '${' ? '}' : ')', 0];
        $i += length $1;
        next;
      } elsif ($kind eq 'shell' && @arith && $c =~ /[()\[\]{}]/) {
        my ($close, $depth) = @{ $arith[-1] };
        my $open = { ')' => '(', ']' => '[', '}' => '{' }->{$close};
        if ($c eq $open) {
          $arith[-1][1]++;
        } elsif ($c eq $close && $depth) {
          $arith[-1][1]--;
        } elsif ($c eq $close) {
          pop @arith;
          $i++ if $close eq ')' && substr($line, $i + 1, 1) eq ')';
        }
        $i++;
        next;
      } elsif ($kind eq 'shell' && substr($line, $i) =~ /\Alet\s/
        && substr($line, 0, $i) =~ /(?:\A|[;&|({]|\b(?:then|do|else))\s*\z/) {
        $let = 1;
        $i += 3;
        next;
      } elsif ($kind eq 'shell' && $c =~ /[;&|]/) {
        $let = 0;
      } elsif (($kind eq 'python' || $kind eq 'toml') && ($c eq "'" || $c eq '"') && substr($line, $i, 3) eq $c x 3) {
        $quote = ($kind eq 'python' && substr($line, 0, $i) =~ $fprefix ? 'f' : '') . $c x 3;
        $i += 3;
        next;
      } elsif ((($c eq "'" || $c eq '"') && ($kind ne 'yaml' || substr($line, 0, $i) =~ /(?:\A|[:,\[{-])\s*\z/))
        || ($c eq '`' && $kind eq 'shell')) {
        $quote = $kind eq 'shell' && $c eq "'" && $i > 0 && substr($line, $i - 1, 1) eq '$' ? "\$'" : $c;
        $quote = "f$c" if $kind eq 'python' && substr($line, 0, $i) =~ $fprefix;
      } elsif (@outer && $c eq ($closer[-1] eq ')' ? '(' : '{')) {
        $depth[-1]++;
      } elsif (@outer && $c eq $closer[-1]) {
        if ($depth[-1]) {
          $depth[-1]--;
        } else {
          $leave->();
        }
      } elsif (@outer && $outer[-1] =~ /\A(?:f|spec)/ && ($c eq '(' || $c eq '[')) {
        $paren[-1]++;
      } elsif (@outer && $outer[-1] =~ /\A(?:f|spec)/ && ($c eq ')' || $c eq ']')) {
        $paren[-1]--;
      } elsif (@outer && $outer[-1] =~ /\A(?:f|spec)/ && $c eq ':' && !$depth[-1] && !$paren[-1]) {
        $quote = 'spec';
      } elsif ($c eq '#' && hash_comment_at($kind, $line, $i)) {
        $hit = 1;
        last;
      } elsif ($kind eq 'shell' && ($i == 0 || substr($line, $i - 1, 1) ne '<') && !@arith && !$let
        && substr($line, $i) =~ /\A<<(?!<)-?\s*\\?(?:(['"])(.+?)\1|([^\s;&|<>()'"\\]+))/) {
        $opens = defined $2 ? $2 : $3;
      }
      $i++;
    }
    push @found, $no if $hit;
    $heredoc = $opens if $opens ne '';
    if ($kind eq 'yaml' && $quote eq '' && $line =~ /(?::|\A\s*-)\s+(?:[&!]\S*\s+)*[|>][-+]?[0-9]?[-+]?\s*(?:#.*)?\z/) {
      my $bare = $line =~ /\A\s*-\s+(?:[&!]\S*\s+)*[|>]/;
      $scalar = length(($line =~ ($bare ? qr/\A( *)/ : qr/\A( *(?:- +)*)/))[0]);
    }
  }
  return @found;
}

my @shell;
for my $path (@ARGV) {
  open my $fh, '<', $path or next;
  my $text = do { local $/; <$fh> };
  close $fh;
  my ($first) = split /\n/, $text, 2;
  $first = '' unless defined $first;
  my $kind = kind_of($path, $first);
  next if $kind eq '';
  if ($kind eq 'shell' && $first !~ /\bzsh\b/) {
    (my $rest = $text) =~ s/\A#!.*//;
    push @shell, [$path, $text] if index($rest, '#') >= 0;
    next;
  }
  my @lines = $kind eq 'notebook' ? notebook_lines($text)
    : $kind eq 'slash' ? slash_lines($text, 0, $path)
    : $kind eq 'css' ? slash_lines($text, 1, $path)
    : $kind eq 'svelte' ? svelte_lines($text)
    : $kind eq 'line' ? lines_of_kind($path)->($text)
    : hash_lines($text, $kind);
  shift @lines if $path =~ m{(?:\A|/)migrations/[^/]+\.py\z} && $first =~ /\A# Generated by Django [0-9]/;
  print "$path:$_\n" for @lines;
}
while (my @batch = splice @shell, 0, 8) {
  my @parses = map { start_parse($_->[1]) } @batch;
  for my $k (0 .. $#batch) {
    my ($path, $text) = @{ $batch[$k] };
    print "$path:$_\n" for shell_comments($text, $parses[$k]);
  }
}
