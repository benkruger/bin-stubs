use strict;
use warnings;
use FindBin;
use JSON::PP;
require "$FindBin::Bin/toml.pl";

my ($mode, @args) = @ARGV;
my %held = map { $_ => 1 } split /\n/, $ENV{HELD} // '';
my $prerelease = qr/[0-9]-?(?:a|b|c|rc|alpha|beta|pre|preview|dev)[0-9.]/;

sub slurp {
  my ($file) = @_;
  open my $in, '<', $file or die "$file: $!\n";
  local $/;
  return scalar <$in>;
}

sub plain {
  my ($name) = @_;
  return lc($name) =~ s/[-_.]+/-/gr;
}

sub reaches {
  my ($range, $version) = @_;
  my @want = split /\./, $range;
  my @have = split /\./, $version;
  for my $part (0 .. $#want) {
    return $want[$part] == $have[$part] if $want[$part] > 0;
    return 0 if $have[$part] > 0;
  }
  return 1;
}

sub python_ranges {
  my ($file) = @_;
  my @rows;
  for my $entry (toml_file($file)) {
    my $table = join '.', @{ $entry->{path} };
    next unless $entry->{type} eq 'string' && $table =~ /\.\[\]\z/;
    next unless $table =~ /\A(?:project\.(?:optional-)?dependencies|dependency-groups|tool\.uv\.dev-dependencies)\./;
    next unless $entry->{value} =~ /\A\s*([A-Za-z0-9][\w.-]*)\s*(\[[^\]]*\])?\s*\(?([^;@]*)(;.*)?\z/;
    my ($name, $range, $start, $end) = ($1, $3, $1 . ($2 // ''), $4 // '');
    next unless $range =~ /~=|==|</;
    push @rows, { line => $entry->{line}, name => $name, range => $entry->{value}, held => scalar $range =~ /==|</,
      loose => $start . $end, to => sub { "$start>=$_[0]$end" } };
  }
  return @rows;
}

sub cargo_ranges {
  my ($file) = @_;
  my (%crate, @rows);
  for my $entry (toml_file($file)) {
    my @path = @{ $entry->{path} };
    shift @path if $path[0] eq 'workspace';
    splice @path, 0, 2 if @path && $path[0] eq 'target';
    next unless @path > 1 && $path[0] =~ /\A(?:dev-|build-)?dependencies\z/;
    my $table = join "\0", @{ $entry->{path} }[0 .. @{ $entry->{path} } - @path + 1];
    my $crate = $crate{$table} //= { name => $path[1] };
    my $field = $path[2] // 'version';
    $crate->{$field} = $entry->{value} if $entry->{type} eq 'string';
    $crate->{line} = $entry->{line} if $field eq 'version';
  }
  for my $crate (sort { $a->{line} <=> $b->{line} } grep { defined $_->{version} } values %crate) {
    my $range = $crate->{version};
    next if defined $crate->{path} || defined $crate->{git} || $range =~ /\A\s*(?:\*|>[^,<]*\z)/;
    my $caret = $range =~ /\A[\s^]*([0-9.]+)\s*\z/ ? $1 : undef;
    push @rows, { line => $crate->{line}, name => $crate->{package} // $crate->{name}, range => $range,
      held => scalar $range =~ /<|\A\s*=/, loose => '*',
      to => sub { defined $caret && reaches($caret, $_[0]) ? $range : $_[0] =~ s/\+.*//r } };
  }
  return @rows;
}

sub toml_moved {
  my ($text, $rows, $locked) = @_;
  my @lines = split /^/, $text;
  for my $row (@$rows) {
    my $to = $locked ? $locked->{ plain($row->{name}) } : undef;
    next if $locked && !defined $to;
    $to = $locked ? $row->{to}->($to) : $row->{loose};
    $lines[$row->{line} - 1] =~ s/(["'])\Q$row->{range}\E\1/$1$to$1/;
  }
  return join '', @lines;
}

sub toml_locked {
  my ($lock) = @_;
  my (%newest, $name);
  for my $entry (toml_file($lock)) {
    my $path = join '.', @{ $entry->{path} };
    $name = plain($entry->{value}) if $path eq 'package.name';
    next unless $path eq 'package.version';
    my $rank = join '.', map { sprintf '%09d', $_ } $entry->{value} =~ /\d+/g;
    $newest{$name}{$rank} = $entry->{value};
  }
  my $pick = $lock =~ /uv\.lock\z/ ? 0 : -1;
  return { map { $_ => $newest{$_}{ (sort keys %{ $newest{$_} })[$pick] } } keys %newest };
}

my $quoted = qr/"[^"]*"/;
my $swift_range = qr/from:\s*$quoted|exact:\s*$quoted|\.upToNextM(?:aj|in)or\(\s*from:\s*$quoted\s*\)|$quoted\s*\.\.[.<]\s*$quoted/;
my $swift_url = qr/\.package\(\s*(?:name:\s*$quoted\s*,\s*)?url:\s*"([^"]*)"\s*,\s*/;
my $xcode_url = qr/repositoryURL = "?([^";]*)"?;\s*requirement = /;

sub identity {
  my ($url) = @_;
  return lc($url =~ s{/+\z}{}r =~ s{\.git\z}{}r =~ s{.*[/:]}{}sr);
}

sub swift_ranges {
  my ($file) = @_;
  my $text = slurp($file);
  my $xcode = $file =~ /\.pbxproj\z/;
  my $pattern = $xcode ? qr/$xcode_url(\{[^}]*\})/ : qr/$swift_url($swift_range)/;
  my @rows;
  while ($text =~ /$pattern/g) {
    my ($url, $range, $from) = ($1, $2, $-[2]);
    next if $xcode && $range !~ /[vV]ersion = [0-9]/;
    push @rows, { line => 1 + (substr($text, 0, $from) =~ tr/\n//), at => $from, name => identity($url), range => $range,
      held => scalar $range =~ /exact|\.\.|versionRange/ };
  }
  return @rows;
}

sub swift_loose {
  my ($file) = @_;
  return '"0.0.0"..<"999999.0.0"' unless $file =~ /\.pbxproj\z/;
  return '{ kind = versionRange; maximumVersion = 999999.0.0; minimumVersion = 0.0.0; }';
}

sub swift_to {
  my ($file, $row, $version) = @_;
  my ($from) = $row->{range} =~ /([0-9][0-9.]*)/;
  my $parts = $row->{range} =~ /NextMinor/ ? 2 : 1;
  my @was = (split /\./, $from)[0 .. $parts - 1];
  my @now = (split /\./, $version)[0 .. $parts - 1];
  return $row->{range} if !$row->{held} && "@was" eq "@now";
  return "from: \"$version\"" unless $file =~ /\.pbxproj\z/;
  return $row->{range} =~ s/kind = \w+/kind = upToNextMajorVersion/r =~ s/\s*maximumVersion = [^;]*;//r
    =~ s/\b(?:minimumV|v)ersion = [^;]*;/minimumVersion = $version;/r;
}

sub swift_moved {
  my ($file, $text, $rows, $locked) = @_;
  for my $row (reverse @$rows) {
    my $version = $locked ? $locked->{ $row->{name} } : undef;
    next if $locked && !defined $version;
    substr($text, $row->{at}, length $row->{range}) = $locked ? swift_to($file, $row, $version) : swift_loose($file);
  }
  return $text;
}

sub swift_locked {
  my ($lock) = @_;
  my $data = decode_json(slurp($lock));
  return { map { identity($_->{location}) => $_->{state}{version} } @{ $data->{pins} } };
}

sub ranges {
  my ($file) = @_;
  return swift_ranges($file) if $file =~ /\.(?:swift|pbxproj)\z/;
  return $file =~ m{(?:\A|/)Cargo\.toml\z} ? cargo_ranges($file) : python_ranges($file);
}

if ($mode eq 'holds') {
  print join("\t", $_->{name}, $_->{range} =~ s/\s+/ /gr), "\n" for grep { $_->{held} } ranges($args[0]);
  exit;
}

my ($file, $lock) = @args;
my @found = ranges($file);
my %given;
$given{ $_->{name} }{ $_->{range} } = 1 for @found;
my @rows = grep { !$held{ $_->{name} } && $_->{range} !~ $prerelease && keys %{ $given{ $_->{name} } } == 1 } @found;
if ($file =~ /\.(?:swift|pbxproj)\z/) {
  print swift_moved($file, slurp($file), \@rows, defined $lock ? swift_locked($lock) : undef);
} else {
  print toml_moved(slurp($file), \@rows, defined $lock ? toml_locked($lock) : undef);
}
