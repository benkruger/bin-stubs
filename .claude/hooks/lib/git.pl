use strict;
use warnings;

our %GIT_WRITERS = map { $_ => 1 } qw(cp mv ln install tee rm);
our ($folder, $branch_known) = ("", 1);
my %PULL_VALUE = map { $_ => 1 } qw(-s -X -o -j --strategy --strategy-option --server-option --jobs --depth --deepen
  --shallow-since --shallow-exclude --upload-pack --refmap --negotiation-tip --cleanup);

sub makes_branch {
  my ($flag, @rest) = grep { !/\A(?:-q|--quiet)\z/ } @_;
  return ($flag // "") eq "-b" && !grep { /\A-/ } @rest;
}

sub git_only_reads {
  my ($sub, @texts) = @_;
  return @texts && $texts[0] =~ /\A(?:list|show)\z/ if $sub eq "stash";
  return grep { /\A(?:--dry-run\z|-[^-e]*n)/ } @texts if $sub eq "clean";
  return makes_branch(@texts) if $sub eq "checkout";
  return 0;
}

sub from_folder {
  my ($text) = @_;
  my $path = $text =~ m{\A[/~\$]} ? $text : "$folder$text";
  $path =~ s{/(?:\.?/)+}{/}g;
  $path =~ s{\A\./|/\.\z}{}g;
  1 while $path =~ s{(\A|/)(?!\.\./)[^/\$]+/\.\.(?:/|\z)}{$1};
  return $path;
}

sub change_folder {
  my ($to) = grep { !/\A-./s } map { $_->{t} } @_;
  $folder = from_folder("$to/") if defined $to;
}

sub in_folder {
  my ($text) = @_;
  return $folder =~ m{(?:\A|/)\.git/} ? from_folder($text) : $text;
}

sub change_branch {
  my @named = grep { !/\A-/ } @_;
  $branch_known = "@named" eq "main";
}

sub check_pull {
  my ($dirs, @rest) = @_;
  my ($k, @named) = (0);
  while ($k < @rest) {
    if ($rest[$k]{t} =~ /\A-/) {
      $k = past_options(\@rest, $k, \%PULL_VALUE);
    } else {
      push @named, $rest[$k++]{t};
    }
  }
  shift @named;
  return unless $branch_known && grep { !m{\$|\A\+?(?:(?:refs/)?heads/)?(?:main|HEAD)(?::|\z)} } @named;
  my @at = $folder eq "" ? () : ("-C", $folder);
  block("merge") if quietly("git", @at, @$dirs, "symbolic-ref", "--short", "HEAD") eq "main";
}

sub git_held {
  my ($text) = @_;
  return $text =~ m{(?:\A|/)\.git/+(?:(?:hooks|ci-passes)(?:/|\z)|config\z)};
}

sub writes_git {
  my ($word, @rest) = @_;
  return 0 unless $GIT_WRITERS{$word};
  my @operands = map { in_folder($_) } grep { !/\A-/ } map { $_->{t} } @rest;
  return 1 if $word =~ /\A(?:mv|tee|rm)\z/ && grep { git_held($_) } @operands;
  return @operands && git_held($operands[-1]);
}

1;
