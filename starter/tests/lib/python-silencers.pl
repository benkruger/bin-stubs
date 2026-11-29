use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/notebook.pl";

my $setters = qr/filterwarnings|simplefilter|catch_warnings/;
my $editors = qr/resetwarnings|_setoption|_add_filter/;
my $api = qr/warn|warn_explicit|WarningMessage|deprecated|formatwarning|showwarning|$setters/;
my $error = qr/\A[rRbBuU]?(["'])error(?::(?:(?!\1)[^\\])*)?\1\z/s;

sub call_args {
  my ($text, $at) = @_;
  my ($depth, $arg, @args) = (1, '');
  while ($depth > 0 && $at < length $text) {
    my $c = substr($text, $at, 1);
    if ($c eq '"' || $c eq "'") {
      my $q = substr($text, $at, 3) eq $c x 3 ? $c x 3 : $c;
      my $j = $at + length $q;
      $j += substr($text, $j, 1) eq '\\' ? 2 : 1 while $j < length $text && substr($text, $j, length $q) ne $q;
      $arg .= substr($text, $at, $j + length($q) - $at);
      $at = $j + length $q;
      next;
    }
    $depth++ if $c =~ /[(\[{]/;
    $depth-- if $c =~ /[)\]}]/;
    if ($depth == 1 && $c eq ',') {
      push @args, $arg;
      $arg = '';
    } elsif ($depth > 0) {
      $arg .= $c;
    }
    $at++;
  }
  push @args, $arg;
  return map { s/\A\s+|\s+\z//gr } grep { /\S/ } @args;
}

sub blank {
  my ($text) = @_;
  my ($code, @literals) = ($text);
  my $n = length $text;
  my $hide = sub { (substr($code, $_[0], 1)) =~ tr/\n/ /c };
  my @stack = (['code', 0]);
  my $i = 0;
  while ($i < $n) {
    my $top = $stack[-1];
    my $c = substr($text, $i, 1);
    if ($top->[0] eq 'string') {
      my (undef, $quote, $f, $start, $open) = @$top;
      if (substr($text, $i, length $quote) eq $quote) {
        push @literals, [$open, substr($text, $start, $i - $start)] unless $f;
        pop @stack;
        $i += length $quote;
      } elsif (length $quote == 1 && $c eq "\n") {
        pop @stack;
      } elsif ($c eq '\\') {
        $hide->($_) for $i, $i + 1;
        $i += 2;
      } elsif ($f && ($c eq '{' || $c eq '}') && substr($text, $i + 1, 1) eq $c) {
        $hide->($_) for $i, $i + 1;
        $i += 2;
      } elsif ($f && $c eq '{') {
        push @stack, ['code', 0, 1];
        $i++;
      } else {
        $hide->($i);
        $i++;
      }
      next;
    }
    if ($top->[0] eq 'spec') {
      if ($c eq '{') {
        push @stack, ['code', 0, 1];
      } elsif ($c eq '}') {
        pop @stack;
        pop @stack;
      } else {
        $hide->($i);
      }
      $i++;
      next;
    }
    my $field = $top->[2];
    if ($c eq '#') {
      $hide->($i++) while $i < $n && substr($text, $i, 1) ne "\n";
      next;
    }
    if (substr($text, $i, 5) =~ /\A([rRbBuUfFtT]{1,2})?("""|'''|"|')/
      && (!defined $1 || $i == 0 || substr($text, $i - 1, 1) !~ /\w/)) {
      my ($prefix, $quote) = ($1 // '', $2);
      my $start = $i + length($prefix) + length($quote);
      push @stack, ['string', $quote, $prefix =~ /[fFtT]/ ? 1 : 0, $start, $i];
      $i = $start;
      next;
    }
    if ($c =~ /[(\[{]/) {
      $top->[1]++;
    } elsif ($c =~ /[)\]}]/ && $top->[1]) {
      $top->[1]--;
    } elsif ($field && $c eq '}') {
      pop @stack;
    } elsif ($field && $top->[1] == 0 && $c eq '!' && substr($text, $i + 1, 1) ne '=') {
      $i++ while $i + 1 < $n && substr($text, $i + 1, 1) =~ /\w/;
    } elsif ($field && $top->[1] == 0 && $c eq ':') {
      push @stack, ['spec'];
    }
    $i++;
  }
  $code =~ s/\\\n/ \n/g;
  return ($code, @literals);
}

sub silencers {
  my ($text) = @_;
  my ($code, @literals) = blank($text);
  my $listed = qr/\bimport\s+(?:[\w.]+(?:\s+as\s+\w+)?\s*,\s*)*/;
  my @mods = grep { $code =~ /$listed\Q$_\E\b(?!\s+as\b)/ } qw(warnings _warnings);
  push @mods, $1 while $code =~ /${listed}_?warnings\s+as\s+(\w+)/g;
  my $mod = @mods ? join('|', map { quotemeta } @mods) : '(?!)';
  my (%imported, @at);
  while ($code =~ /\bfrom\s+_?warnings\s+import\s+(\([^)]*\)|(?:[^\n\\;]|\\\n)*)/g) {
    my ($list, $from) = ($1, $-[1]);
    while ($list =~ /(\*|\b\w+)(\s+as\s+\w+)?/g) {
      my ($name, $renamed, $at) = ($1, defined $2, $from + $-[1]);
      if ($name =~ /\A(?:$setters)\z/ && !$renamed) {
        $imported{$at} = 1;
      } elsif ($name !~ /\A(?:$api)\z/ || $name =~ /\A(?:$setters)\z/) {
        push @at, $at;
      }
    }
  }
  while ($code =~ /(?<![\w.])($mod)\b/g) {
    my ($start, $end) = ($-[0], $+[0]);
    my ($before, $after) = (substr($code, 0, $start), substr($code, $end));
    next if $before =~ /$listed\z|\bfrom\s+\z|\bas\s+\z/;
    next if $after =~ /\A\s*\.\s*(?:$api)\b(?!\s*=(?!=))/;
    next if $before =~ /[(,]\s*\z/ && $after =~ /\A\s*=(?!=)/;
    push @at, $start;
  }
  while ($code =~ /\b($setters)\b/g) {
    my ($name, $start, $resume) = ($1, $-[0], pos $code);
    next if $imported{$start} || substr($code, 0, $start) =~ /\bdef\s+\z/;
    my ($paren) = substr($code, $resume) =~ /\A(\s*\()/;
    unless (defined $paren) {
      push @at, $start;
      next;
    }
    my @args = call_args($text, $resume + length $paren);
    pos($code) = $resume;
    if (grep { /\A\*/ } @args) {
      push @at, $start;
      next;
    }
    my $before = substr($code, 0, $start);
    if ($name eq 'filterwarnings' && $before =~ /\.\s*\z/ && $before !~ /(?<![\w.])(?:$mod)\s*\.\s*\z/) {
      push @at, $start if grep { !/\A\w+\s*=/ && !/$error/ } @args;
      next;
    }
    my ($action) = map { /\Aaction\s*=\s*(.*)\z/s ? $1 : () } @args;
    $action //= $args[0] if $name ne 'catch_warnings' && @args && $args[0] !~ /\A\w+\s*=/;
    push @at, $start if defined $action && $action ne 'None' && $action !~ $error;
  }
  push @at, $-[0] while $code =~ /\b(?:$editors)\b/g;
  for my $literal (@literals) {
    my ($open, $body) = @$literal;
    my $before = substr($code, 0, $open);
    push @at, $open if ($body =~ /\A_?warnings\z/ && $before =~ /\b(?:import_module|__import__)\s*\(\s*\z|\bmodules\s*\[\s*\z/)
      || $body =~ /\A(?:warnings\.)?(?:$setters|$editors)\z/
      || $body =~ /\Awarnings\.(?:filters|warn)\z/
      || ($body =~ /\A(?:filters|warn)\z/ && $before =~ /\b(?:$mod)\s*,\s*\z/);
  }
  return @at;
}

sub line_of {
  my ($text, $at) = @_;
  return (substr($text, 0, $at) =~ tr/\n//) + 1;
}

for my $path (@ARGV) {
  open my $fh, '<', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  close $fh;
  my %seen;
  my @sources = [$text, undef];
  if ($path =~ /\.ipynb\z/) {
    my $cells = notebook_cells($text);
    @sources = $cells ? @$cells : ();
  }
  for my $source (@sources) {
    my ($body, $lines_of) = @$source;
    for my $at (silencers($body)) {
      my $no = line_of($body, $at);
      $no = $lines_of->[$no - 1] // $lines_of->[-1] if $lines_of;
      print "$path:$no\n" unless $seen{$no}++;
    }
  }
}
