use strict;
use warnings;
use File::Basename qw(dirname);
use JSON::PP;

our ($top, $unresolved, %scanned, @own, @found, @env_lock);

require(dirname(__FILE__) . "/rust_reads.pl");

@env_lock = ("Cargo.lock", qr/^name = "dotenvy?"$/m);

sub may_leave {
  my ($file) = @_;
  our $app;
  my $base = abs_path(dirname($file));
  return 1 unless inside($base);
  my $text = slurp($file);
  my $depth = () = substr("$base/", length $app) =~ m{/}g;
  my $climbs = () = $text =~ /\.\.(?![.\w])/g;
  return $climbs >= $depth || $text =~ m{(?:["\x27=\s]|\A)(?:~/|/\w)|\$\{?\w};
}

my (%packages, %loaded);
my $load = sub {
  my ($manifest) = @_;
  return if $packages{$manifest} || $loaded{$manifest}++;
  open my $saved, ">&", \*STDERR or die "stderr: $!\n";
  open STDERR, ">", "/dev/null" or die "stderr: $!\n";
  my $json = "";
  if (open my $cargo, "-|", "cargo", "metadata", "--format-version", "1", "--no-deps", "--offline",
    "--manifest-path", $manifest) {
    local $/;
    $json = <$cargo> // "";
    close $cargo or $json = "";
  }
  open STDERR, ">&", $saved or die "stderr: $!\n";
  my $data = eval { JSON::PP->new->decode($json) };
  unless (ref $data eq "HASH") {
    $unresolved = $manifest if may_leave($manifest) || slurp($manifest) =~ /\bworkspace\s*=/;
    return;
  }
  for my $package (@{ $data->{packages} }) {
    my $path = abs_path($package->{manifest_path}) // next;
    $packages{$path} = [$package, $data->{workspace_root}];
  }
};
my @queue;
for my $manifest (grep { m{(?:\A|/)Cargo\.toml\z} } @own) {
  my $real = abs_path($manifest) // next;
  $load->($real);
  push @queue, grep { inside($_) } keys %packages;
}
my @roots;
while (defined(my $manifest = shift @queue)) {
  next if $scanned{$manifest}++;
  $load->($manifest);
  my ($package, $workspace) = @{ $packages{$manifest} // next };
  note("$workspace/$_") for qw(Cargo.toml Cargo.lock);
  for my $target (@{ $package->{targets} }) {
    my $source = abs_path($target->{src_path}) // next;
    next if hashed_already($source) || foreign($source, $top);
    note(dirname($source));
    push @roots, $source;
  }
  for my $dependency (@{ $package->{dependencies} }) {
    next unless defined $dependency->{path};
    note($dependency->{path});
    push @queue, abs_path("$dependency->{path}/Cargo.toml") // next unless foreign($dependency->{path}, $top);
  }
}
my @sources = (grep({ /\.rs\z/ } @own, @found), @roots);
for my $source (@sources) {
  my $real = abs_path($source) // next;
  my $dir = dirname($real);
  my $text = slurp($real);
  next unless $text =~ /\binclude/;
  my $home = $dir;
  $home = dirname($home) until -f "$home/Cargo.toml" && !foreign($home, $top) || $home eq "/";
  note($_) for map { resolve($dir, $_) } rust_reads($text, $home);
}

1;
