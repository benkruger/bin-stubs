use strict;
use warnings;
use File::Basename qw(dirname);
use JSON::PP;

our ($app, $top, %missing, %scanned, @own, @found);

my @queue = grep { m{(?:\A|/)Package\.swift\z} } @own;
my @projects = grep { m{\.xcodeproj/project\.pbxproj\z} } @own;
for my $space (grep { m{\.xcworkspace/contents\.xcworkspacedata\z} } @own) {
  my $base = dirname(dirname(abs_path($space) // next));
  my $text = slurp($space);
  while ($text =~ /\blocation\s*=\s*"(?:group|container|absolute):([^"]+)"/g) {
    my $ref = resolve($base, $1);
    next unless -e $ref && !foreign($ref, $top);
    note($ref);
    push @queue, "$ref/Package.swift" if -f "$ref/Package.swift";
    push @projects, "$ref/project.pbxproj" if -f "$ref/project.pbxproj";
  }
}
for my $project (@projects) {
  my $base = dirname(dirname(abs_path($project) // next));
  open my $plist, "-|", "plutil", "-convert", "json", "-o", "-", abs_path($project) or die "plutil: $!\n";
  my $objects = JSON::PP->new->decode(do { local $/; <$plist> })->{objects};
  my %parent;
  for my $id (keys %$objects) {
    $parent{$_} = $id for @{ $objects->{$id}{children} // [] };
  }
  my $place;
  $place = sub {
    my ($id) = @_;
    my ($path, $tree) = @{ $objects->{$id} }{qw(path sourceTree)};
    my $from = ($tree // "<group>") eq "SOURCE_ROOT" ? $base : ($tree // "<group>") ne "<group>" ? undef
      : defined $parent{$id} ? $place->($parent{$id}) : $base;
    return defined $from && length($path // "") ? "$from/$path" : $from;
  };
  for my $id (sort keys %$objects) {
    my $object = $objects->{$id};
    my $dep = defined $object->{relativePath} ? resolve($base, $object->{relativePath})
      : ($object->{isa} // "") =~ /\APBXFile/ && length($object->{path} // "") ? $place->($id) : undef;
    next unless defined $dep;
    1 while $dep =~ s{/(?!\.\.?/)[^/]+/\.\.(?=/|\z)}{};
    my $held = -e $dep && !foreign($dep, $top);
    $missing{path_label($dep, $app, $top)} = $dep unless $held || inside($dep);
    next unless $held;
    note($dep);
    push @queue, "$dep/Package.swift" if -f "$dep/Package.swift";
  }
}
my @settings = grep { /\.xcconfig\z/ } @own, @found;
while (defined(my $settings = shift @settings)) {
  my $real = abs_path($settings) // next;
  next if $scanned{$real}++;
  my $text = slurp($real);
  while ($text =~ /^[ \t]*#include\??[ \t]*"([^"<]+)"/mg) {
    my $path = resolve(dirname($real), $1);
    named($path);
    push @settings, $path if -f $path && !foreign($path, $top);
  }
}
while (defined(my $manifest = shift @queue)) {
  my $real = abs_path($manifest) // next;
  next if $scanned{$real}++;
  my $dir = dirname($real);
  my $text = slurp($real);
  while ($text =~ /\.package\s*\(\s*(?:name\s*:\s*"[^"]*"\s*,\s*)?path\s*:\s*"([^"]+)"/g) {
    my $dep = resolve($dir, $1);
    next unless -d $dep && !foreign($dep, $top);
    note($dep);
    push @queue, "$dep/Package.swift";
  }
}

1;
