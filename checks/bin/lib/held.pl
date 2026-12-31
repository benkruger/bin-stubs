use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/toml.pl";

my ($file) = @ARGV;

sub held {
  my ($name, $range) = @_;
  print "$name\t", $range =~ s/\s+/ /gr, "\n";
}

sub python_holds {
  for my $entry (toml_file($file)) {
    my $table = join '.', @{ $entry->{path} };
    next unless $entry->{type} eq 'string' && $table =~ /\A(?:project\.(?:optional-)?dependencies|dependency-groups)\..*\.?\[\]\z/;
    next unless $entry->{value} =~ /\A\s*([A-Za-z0-9][\w.-]*)\s*(?:\[[^\]]*\])?\s*\(?([^;@]*)/;
    my ($name, $range) = ($1, $2);
    held($name, $entry->{value}) if $range =~ /==|</;
  }
}

sub cargo_holds {
  my %crate;
  for my $entry (toml_file($file)) {
    my @path = @{ $entry->{path} };
    shift @path if $path[0] eq 'workspace';
    splice @path, 0, 2 if @path && $path[0] eq 'target';
    next unless @path > 1 && $path[0] =~ /\A(?:dev-|build-)?dependencies\z/;
    $crate{"$path[0] $path[1]"}{name} //= $path[1];
    $crate{"$path[0] $path[1]"}{ $path[2] // 'version' } = $entry->{value} if $entry->{type} eq 'string';
  }
  for my $crate (map { $crate{$_} } sort keys %crate) {
    next if !defined $crate->{version} || defined $crate->{path} || defined $crate->{git};
    held($crate->{package} // $crate->{name}, $crate->{version}) if $crate->{version} =~ /<|\A\s*=/;
  }
}

sub swift_holds {
  my $text = do { local $/; open my $in, '<', $file or die "$file: $!\n"; <$in> };
  my $quoted = qr/"[^"]*"/;
  my $pattern = $file =~ /\.pbxproj\z/
    ? qr/repositoryURL = "?([^";]*)"?;\s*requirement = (\{[^}]*(?:exact|versionRange)[^}]*\})/
    : qr/\.package\(\s*(?:name:\s*$quoted\s*,\s*)?url:\s*"([^"]*)"\s*,\s*(exact:\s*$quoted|$quoted\s*\.\.[.<]\s*$quoted)/;
  while ($text =~ /$pattern/g) {
    my ($url, $range) = ($1, $2);
    held(lc($url =~ s{/+\z}{}r =~ s{\.git\z}{}r =~ s{.*[/:]}{}sr), $range);
  }
}

if ($file =~ /\.(?:swift|pbxproj)\z/) {
  swift_holds();
} elsif ($file =~ m{(?:\A|/)Cargo\.toml\z}) {
  cargo_holds();
} else {
  python_holds();
}
