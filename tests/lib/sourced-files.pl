use strict;
use warnings;
use Cwd qw(abs_path getcwd);
use JSON::PP;

my $rcs = shift;
my @rcs = splice @ARGV, 0, $rcs;
my $candidate = qr/(?<![^\s;&|(){}!`])(?:source|\.)\s+\S/;
my $opener = qr/\A(?:if|then|elif|else|while|until|do|time|command|builtin|exec)\z|[^\w.\/-]/;
my $calls_json = <<'JQ';
def source: .Parts | length == 1 and (.[0].Value | IN(".", "\\.", "source", "command", "builtin"));
[.. | objects | select(.Type? == "CallExpr") | .Args // [] | select(length > 1 and (.[0] | source))]
JQ
my $parse = 'set -o pipefail; shfmt -ln bash --to-json <"$1" | jq -c "$2"';
my $here = abs_path(getcwd());
my (%seen, %calls_of, %lines_of, $unknown);

sub dir_of { return $_[0] =~ m{\A(.*)/} ? $1 : '.' }

sub folders { return map { split /:/ } $_[0] =~ /\bsource-path=(["\x27]?)(.*?)\1(?=\s|\z)/ ? $2 : () }

sub lines_in {
  my ($path) = @_;
  open my $in, '<', $path or die "$path: $!\n";
  my @lines = <$in>;
  close $in;
  return @lines;
}

sub named_path {
  my ($word) = @_;
  my ($text, $led) = ('', 0);
  my @parts = @{ $word->{Parts} // [] };
  while (my $part = shift @parts) {
    my $type = $part->{Type} // '';
    if ($type eq 'DblQuoted') {
      unshift @parts, @{ $part->{Parts} // [] };
    } elsif ($type eq 'Lit' || $type eq 'SglQuoted') {
      $text .= $part->{Value} // '';
    } elsif (length $text) {
      return;
    } else {
      $led = 1;
    }
  }
  return $led ? $text =~ s/\A\/+//r : $text;
}

sub candidates {
  my ($line) = @_;
  my $count = 0;
  while ($line =~ /$candidate/g) {
    my ($word) = substr($line, 0, $-[0]) =~ /(\S+)\s+\z/;
    $count++ if !defined $word || $word =~ $opener;
  }
  return $count;
}

sub source_calls {
  my ($script) = @_;
  open my $out, '-|', 'bash', '-c', $parse, '_', $script, $calls_json or die "bash: $!\n";
  my $json = do { local $/; <$out> };
  close $out or return 'unread';
  my @calls;
  for my $words (@{ JSON::PP->new->utf8->max_depth(4096)->decode($json) }) {
    my @names = map { named_path($_) // '' } @$words;
    while (@names > 1 && $names[0] =~ /\A(?:command|builtin)\z/) {
      shift @names;
      shift @$words;
    }
    push @calls, [$words->[0]{Pos}{Line}, named_path($words->[1])] if @names > 1 && $names[0] =~ /\A(?:\\?\.|source)\z/;
  }
  return \@calls;
}

my @shared = map { folders($_) } map { lines_in($_) } grep { -f } @rcs;
my @queue = map { [$_, dir_of($_), @shared] } @ARGV;
while (my $next = shift @queue) {
  my ($script, $home, @search) = @$next;
  next if $seen{"$home $script"}++;
  my @lines = @{ $lines_of{$script} //= [lines_in($script)] };
  push @search, map { folders($_) } grep { /\A\s*#\s*shellcheck\s/ } @lines;
  my @bases = ('.', dir_of($script), $home, map { s/\ASCRIPTDIR/$home/r } @search);
  my $follow = sub {
    my ($path) = @_;
    return 1 if $path eq '/dev/null';
    my @real = map { -f $_ ? abs_path($_) : () } $path =~ m{\A/} ? $path : map { "$_/$path" } @bases;
    for my $real (@real) {
      print $real =~ s{\A\Q$here\E/}{}r, "\n" unless $seen{$real}++;
      push @queue, [$real, $home, @search];
    }
    return scalar @real;
  };
  my ($named, $doubt, %known) = (0, 0);
  for my $k (0 .. $#lines) {
    my $line = $lines[$k];
    if ($line =~ /\A\s*#/) {
      $named = $follow->($1) if $line =~ /\A\s*#\s*shellcheck\s.*\bsource=(\S+)/;
      next;
    }
    my $count = candidates($line) or next;
    my $found = grep { $follow->($_) } $line =~ /(?:^|[;&|])\s*(?:source|\.)\s+["\x27]?(?:\$\w+\/|\$\{\w+\}\/)?([^\s"\x27\$;&|]+)/g;
    if ($named || $found == $count) {
      $known{ $k + 1 } = 1;
    } else {
      $doubt = 1;
    }
    $named = 0;
  }
  next unless $doubt;
  my $calls = $calls_of{$script} //= source_calls($script);
  $unknown = 1 if $calls eq 'unread';
  for my $call (grep { !$known{ $_->[0] } } @{ ref $calls ? $calls : [] }) {
    $unknown = 1 unless defined $call->[1] && $follow->($call->[1]);
  }
}
print "//unknown\n" if $unknown;
