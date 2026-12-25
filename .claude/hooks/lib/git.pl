use strict;
use warnings;

sub clean_is_dry {
  my @texts = @_;
  my $dry = 0;
  while (defined(my $t = shift @texts)) {
    last if $t eq "--";
    if ($t =~ /\A--(no-)?dry(?:-run)?\z/) {
      $dry = !$1;
    } elsif ($t eq "--exclude" || $t =~ /\A-[^-e]*e\z/) {
      shift @texts;
      $dry = 1 if $t =~ /\A-[^-e]*n/;
    } elsif ($t =~ /\A-[^-e]*n/) {
      $dry = 1;
    }
  }
  return $dry;
}

sub makes_branch {
  my @rest = @_;
  my ($named, $starts) = (0, 0);
  while (defined(my $w = shift @rest)) {
    if ($w->{lit} && $w->{t} eq "-b" && !$named && @rest) {
      return 0 if $rest[0]{unq};
      shift @rest;
      $named = 1;
    } elsif (!$w->{lit}) {
      return 0;
    } elsif ($w->{t} !~ /\A-/) {
      return 0 if ++$starts > 1;
    } elsif ($w->{t} !~ /\A(?:-q|--quiet|-t|--track|--no-track)\z/) {
      return 0;
    }
  }
  return $named;
}

sub git_only_reads {
  my ($sub, @rest) = @_;
  my @texts = map { $_->{t} } @rest;
  return @texts && $texts[0] =~ /\A(?:list|show)\z/ if $sub eq "stash";
  return clean_is_dry(@texts) if $sub eq "clean";
  return makes_branch(@rest) if $sub eq "checkout";
  return @texts == 1 && $texts[0] =~ /\A--show-current-patch(?:=(?:diff|raw))?\z/ if $sub =~ /\A(?:am|rebase)\z/;
  return !@texts || ($texts[0] =~ /\A(?:-l|--list)\z/ && !grep { /\A-/ } @texts[1 .. $#texts]) if $sub eq "replace";
  return 0;
}

sub forces_branch {
  my @texts = @_;
  my $force = last_setting("force", "f", @texts);
  my ($remote, @specs) = grep { !/\A-/ } @texts;
  for my $spec (@specs) {
    next if $spec =~ m{://|\A[^:/]*@};
    my ($plus, $to) = $spec =~ /\A(\+?)[^:]*:(.+)\z/s or next;
    return 1 if ($plus || $force) && $to =~ m{\A(?!refs/(?!heads/))};
  }
  return 0;
}

our %GIT_WRITERS = map { $_ => 1 } qw(cp mv ln install rsync tee rm dd);
our ($folder, $folder_known, $branch_known) = ("", 1, 1);
my %PULL_VALUE = map { $_ => 1 } qw(-s -X -o -j --strategy --strategy-option --server-option --jobs --depth --deepen
  --shallow-since --shallow-exclude --upload-pack --refmap --negotiation-tip --cleanup);

sub this_repo {
  my ($text) = @_;
  return defined $text && $text =~ m{\A\.(?:/+\.?)*\z};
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
  my ($word, @rest) = @_;
  my ($to) = grep { $_->{t} !~ /\A-./s } @rest;
  $to = { t => "~", lit => 0 } if !$to || $word eq "popd" || $to->{t} eq "-";
  $folder_known = $to->{lit} && ($folder_known || $to->{t} =~ m{\A/});
  $folder = from_folder("$to->{t}/");
}

sub in_folder {
  my ($text) = @_;
  return $folder =~ m{(?:\A|/)\.git/} ? from_folder($text) : $text;
}

sub change_branch {
  my ($elsewhere, @texts) = @_;
  @texts = grep { !/\A(?:-q|--quiet)\z/ } @texts;
  my $main = @texts == 1 && $texts[0] eq "main";
  $branch_known = $main ? "main $folder" : 0 unless $main && $elsewhere;
}

sub check_pull {
  my ($dirs, @rest) = @_;
  my ($k, @named) = (0);
  while ($k < @rest) {
    if ($rest[$k]{t} =~ /\A-/) {
      $k = read_options(\@rest, $k, \%PULL_VALUE, {}, sub { });
    } else {
      push @named, $rest[$k++];
    }
  }
  shift @named;
  return unless $folder_known && $branch_known;
  return unless grep { $_->{t} !~ m{\$|\A\+?(?:(?:refs/)?heads/)?(?:main|HEAD)(?::|\z)} } @named;
  my @at = $folder eq "" ? () : ("-C", $folder);
  block("merge") if $branch_known eq "main $folder" && !@$dirs;
  block("merge") if quietly("git", @at, @$dirs, "symbolic-ref", "--short", "HEAD") eq "main";
}

sub braces {
  my ($text) = @_;
  return $text if $text =~ tr/{// > 6 || $text !~ /\A(.*?)\{([^{}]*,[^{}]*)\}(.*)\z/s;
  my ($before, $inside, $after) = ($1, $2, $3);
  return map { braces("$before$_$after") } split /,/, $inside, -1;
}

sub git_held {
  my ($text) = @_;
  for my $path (braces($text)) {
    my ($name, $below) = $path =~ m{(?:\A|/)\.git/+([^/]+)(/.*)?\z}s or next;
    my $like = join "", map { $_ eq "*" ? ".*" : $_ eq "?" || /\A\[./ ? "." : quotemeta } $name =~ /\[[^\]]+\]|./gs;
    return 1 if "hooks" =~ /\A$like\z/ || "ci-passes" =~ /\A$like\z/;
    return 1 if !$below && grep { /\A$like\z/ } qw(config config.worktree);
  }
  return 0;
}

my %RSYNC_VALUE = map { $_ => 1 } qw(--address --backup-dir --block-size --bwlimit --checksum-choice --checksum-seed
  --chmod --chown --compare-dest --compress-choice --compress-level --contimeout --copy-as --copy-dest --debug
  --early-input --exclude --exclude-from --files-from --filter --groupmap --iconv --include --include-from --info
  --link-dest --log-file --log-file-format --max-alloc --max-delete --max-size --min-size --modify-window
  --only-write-batch --out-format --outbuf --partial-dir --password-file --port --protocol --read-batch
  --remote-option --rsh --rsync-path --skip-compress --sockopts --stop-after --stop-at --suffix --temp-dir --timeout
  --usermap --write-batch);

sub rsync_to {
  my @rest = @_;
  my $to = "";
  while (defined(my $w = shift @rest)) {
    if ($w->{t} eq "--") {
      $to = $rest[-1]{t} if @rest;
      last;
    }
    if ($RSYNC_VALUE{ $w->{t} } || $w->{t} =~ /\A-[^-efTBM@]*[efTBM@]\z/) {
      shift @rest;
    } elsif ($w->{t} !~ /\A-/) {
      $to = $w->{t};
    }
  }
  return $to;
}

sub writes_git {
  my ($word, @rest) = @_;
  return 0 unless $GIT_WRITERS{$word};
  @rest = map { $_->{t} =~ /\A-/ ? $_ : { %$_, t => in_folder($_->{t}) } } @rest;
  return grep { $_->{t} =~ /\Aof=(.*)\z/s && git_held($1) } @rest if $word eq "dd";
  my @operands = grep { $_->{t} !~ /\A-/ } @rest;
  return 1 if $word =~ /\A(?:mv|tee|rm)\z/ && grep { git_held($_->{t}) } @operands;
  return 0 if $word eq "tee" || $word eq "rm";
  my $rsync = $word eq "rsync";
  my ($into) = $rsync ? () : grep { defined } map { option_value(\@rest, $_, ["-t", "--target-directory"]) } 0 .. $#rest;
  my $to = $rsync ? rsync_to(@rest) : $into ? $into->{t} : @operands ? $operands[-1]{t} : "";
  return 1 if git_held((braces($to))[-1]);
  return $to =~ m{(?:\A|/)\.git/?\z} && grep { $_->{t} =~ m{(?:\A|/)(?:hooks|config)/?\z} } @operands;
}

sub gh_changes_ref {
  my @rest = @_;
  my $method = "";
  for my $k (0 .. $#rest) {
    my $value = option_value(\@rest, $k, ["-X", "--method"]);
    $value = { %{ $rest[$k] }, t => $1 } if !$value && $rest[$k]{t} =~ /\A-X(.+)\z/s;
    next unless $value;
    return 1 unless $value->{lit};
    $method = uc $value->{t};
  }
  return 1 if $method =~ /\A(?:PATCH|DELETE)\z/;
  return 0 if $method eq "GET";
  return 1 if grep { $_->{t} =~ /\A--input(?:=|\z)|method-override/i } @rest;
  return grep { $_->{t} =~ /\A(?:-[fF]|--field=|--raw-field=)?force(?:\[|=|\z)/ } @rest;
}

1;
