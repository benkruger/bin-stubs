use strict;
use warnings;
use File::Basename qw(basename dirname);

our ($app, $top, $unresolved, %scanned, @own, @left_out);

require(dirname(__FILE__) . "/shell_reads.pl");

my $is_script = sub { -f $_[0] && ($_[0] =~ /\.(?:sh|bash)\z/ || slurp($_[0]) =~ /\A#![^\n]*\b(?:ba)?sh\b/) };
my (%trees, %texts, %listed);
my $listed = sub {
  %listed = map { $_ => 1 } git_files($top) unless %listed;
  return $listed{ $_[0] };
};
my @scripts = map { abs_path($_) // () } grep { $is_script->($_) } @own;
my $names = join "|", map { quotemeta basename($_) } @left_out;
my @queue;
for my $script (@scripts) {
  my $text = slurp($script);
  my $climbs = () = $text =~ m{\.\.(?![.\w])|\bdirname\b|%/\*}g;
  my $depth = () = substr($script, length $app) =~ m{/}g;
  next unless $climbs > $depth || $text =~ /\.env\b/ || $text =~ m{(?:^|[\s"\x27=(])\.\./|--show-toplevel}m
    || length $names && $text =~ /$names/;
  push @queue, [$script, dirname($script)];
}
while (my @round = grep { !$scanned{"$_->[0]\0$_->[1]"}++ } splice @queue) {
  my %wanted = map { $_->[0] => 1 } grep { !exists $trees{ $_->[0] } } @round;
  %trees = (%trees, eval { shell_trees(8, sort keys %wanted) });
  for (@round) {
    my ($file, $start) = @$_;
    my $tree = $trees{$file};
    unless ($tree) {
      $unresolved = $file;
      next;
    }
    $texts{$file} //= slurp($file);
    my ($sourced, $named, $given) = map { [grep { !foreign($_, $top) } @$_] }
      shell_reads($tree, $texts{$file}, $file, $start, $app, $top);
    named($_) for grep { m{/\.env(?:\.[^/]*)?\z} } @$sourced, @$named;
    for my $path (map { abs_path($_) // () } @$sourced) {
      next if hashed_already($path);
      note($path);
      push @queue, [$path, $start];
    }
    for my $path (map { abs_path($_) // () } @$named) {
      next if hashed_already($path) || index($path, "$top/") != 0 || !$listed->($path);
      note($path);
      push @queue, [$path, dirname($path)] if $is_script->($path);
    }
    for my $path (map { abs_path($_) // () } @$given) {
      next if inside($path) || index($path, "$top/") != 0 || index("$app/", "$path/") == 0;
      note($_) for $listed->($path) ? $path : grep { index($_, "$path/") == 0 } keys %listed;
    }
  }
}

1;
