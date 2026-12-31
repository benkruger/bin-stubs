use strict;
use warnings;
use JSON::PP;

my ($file, $lock) = @ARGV;
my %held = map { $_ => 1 } split /\n/, $ENV{HELD} // '';
my $xcode = $file =~ /\.pbxproj\z/;
my $quoted = qr/"[^"]*"/;
my $swift_range = qr/from:\s*$quoted|exact:\s*$quoted|\.upToNextM(?:aj|in)or\(\s*from:\s*$quoted\s*\)|$quoted\s*\.\.[.<]\s*$quoted/;
my $swift_url = qr/\.package\(\s*(?:name:\s*$quoted\s*,\s*)?url:\s*"([^"]*)"\s*,\s*/;
my $xcode_url = qr/repositoryURL = "?([^";]*)"?;\s*requirement = /;

sub slurp {
  my ($path) = @_;
  open my $in, '<', $path or die "$path: $!\n";
  local $/;
  return scalar <$in>;
}

sub identity {
  my ($url) = @_;
  return lc($url =~ s{/+\z}{}r =~ s{\.git\z}{}r =~ s{.*[/:]}{}sr);
}

sub ranges {
  my ($text) = @_;
  my $pattern = $xcode ? qr/$xcode_url(\{[^}]*\})/ : qr/$swift_url($swift_range)/;
  my @rows;
  while ($text =~ /$pattern/g) {
    my ($name, $range, $from) = (identity($1), $2, $-[2]);
    next if $held{$name} || ($xcode && $range !~ /[vV]ersion = [0-9]/);
    push @rows, { at => $from, name => $name, range => $range };
  }
  return @rows;
}

sub loosened {
  return '"0.0.0"..<"999999.0.0"' unless $xcode;
  return '{ kind = versionRange; maximumVersion = 999999.0.0; minimumVersion = 0.0.0; }';
}

sub moved {
  my ($range, $version) = @_;
  my ($from) = $range =~ /([0-9][0-9.]*)/;
  my $parts = $range =~ /NextMinor/ ? 2 : 1;
  my @was = (split /\./, $from)[0 .. $parts - 1];
  my @now = (split /\./, $version)[0 .. $parts - 1];
  return $range if $range !~ /exact|\.\.|versionRange/ && "@was" eq "@now";
  return "from: \"$version\"" unless $xcode;
  return $range =~ s/kind = \w+/kind = upToNextMajorVersion/r =~ s/\s*maximumVersion = [^;]*;//r
    =~ s/\b(?:minimumV|v)ersion = [^;]*;/minimumVersion = $version;/r;
}

my %version;
%version = map { identity($_->{location}) => $_->{state}{version} } @{ decode_json(slurp($lock))->{pins} } if defined $lock;
my $text = slurp($file);
for my $row (reverse ranges($text)) {
  substr($text, $row->{at}, length $row->{range}) = defined $lock ? moved($row->{range}, $version{ $row->{name} }) : loosened();
}
print $text;
