use strict;
use warnings;
use Cwd qw(abs_path getcwd);
use JSON::PP;

my $rcs = shift;
my @rcs = splice @ARGV, 0, $rcs;
my $calls_json = <<'JQ';
def source: .Parts | length == 1 and (.[0].Value | IN(".", "source"));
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
    my $type = $part->{Type};
    if ($type eq 'DblQuoted') {
      unshift @parts, @{ $part->{Parts} // [] };
    } elsif ($type eq 'Lit') {
      $text .= $part->{Value};
    } else {
      $led = 1;
    }
  }
  return $led ? $text =~ s/\A\/+//r : $text;
}

sub source_calls {
  my ($script) = @_;
  open my $out, '-|', 'bash', '-c', $parse, '_', $script, $calls_json or die "bash: $!\n";
  my $json = do { local $/; <$out> };
  close $out or return 'unread';
  return [map { [$_->[0]{Pos}{Line}, named_path($_->[1])] } @{ JSON::PP->new->utf8->max_depth(4096)->decode($json) }];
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
  my %named = map { $lines[$_] =~ /\A\s*#\s*shellcheck\s.*\bsource=(\S+)/ && $follow->($1) ? ($_ + 2 => 1) : () } 0 .. $#lines;
  next unless grep { /(?:source|\.)\s/ } @lines;
  my $calls = $calls_of{$script} //= source_calls($script);
  $unknown = 1 if $calls eq 'unread';
  for my $call (grep { !$named{ $_->[0] } } @{ ref $calls ? $calls : [] }) {
    $unknown = 1 unless $follow->($call->[1]);
  }
}
print "//unknown\n" if $unknown;
