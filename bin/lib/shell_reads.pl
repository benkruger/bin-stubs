use strict;
use warnings;
use File::Basename qw(basename dirname);
use File::Glob qw(bsd_glob);
use IO::Select;
use JSON::PP;

my $shell_reducer = <<'JQ';
def part:
  def word: [(.Parts // [])[] | part];
  def calls: .Cmd
    | if .Type == "CallExpr" then [(.Args // [])[] | word]
      elif .Type == "BinaryCmd" then (.X | calls), (.Y | calls)
      elif .Type == "Block" or .Type == "Subshell" then (.Stmts // [])[] | calls
      else empty end;
  if .Type == "Lit" then ["bare", (.Value // "")]
  elif .Type == "SglQuoted" then ["text", (.Value // "")]
  elif .Type == "DblQuoted" then ["quoted", word]
  elif .Type == "ParamExp" and .Param then ["var", .Param.Value, (.Exp.Word // null | if . then word else null end)]
  elif .Type == "CmdSubst" then ["run", [(.Stmts // [])[] | calls]]
  else ["unknown"] end;
def word: [(.Parts // [])[] | part];
def named: (.Args[0].Parts // []) | if length == 1 then .[0].Value else null end;
def telling: any(.[]; .[0] == "var" or .[0] == "run" or .[0] == "quoted" or (.[1] // "" | . == ".." or startswith(".env") or contains("/")));
def inner: recurse(if type == "object" then .[] | select(type == "array" or type == "object" and (has("Offset") | not))
  elif type == "array" then .[] else empty end);
if . == null then null else [inner | objects | select(.Type == "FuncDecl") | .Name.Value] as $own | [inner | objects
  | if .Type == "CallExpr" and .Args then named as $name
      | ([.Args[] | word | select(telling)] | select(length > 0) | ["run", $name, .]),
        (select(any($own[]; . == $name)) | ["call", $name, [.Args[1:][] | word]])
    elif (.Name | type) == "object" then .Name.Value as $name
      | (.Value // empty), ((.Array.Elems // [])[] | .Value // empty), ((.Items // [])[])
      | word | select(length > 0) | ["var", $name, .]
    elif .OpPos and .Word and (.Type | not) then [ "send", .OpPos.Offset, (.Word | word | select(telling))]
    else empty end] | unique end
JQ

sub shell_trees {
  my ($jobs, @files) = @_;
  my $script = 'for file; do shfmt --to-json <"$file" 2>/dev/null || echo null; done | jq -c "$0"';
  my (@batches, @running, %trees);
  my $next = 0;
  push @{ $batches[$next++ % $jobs] }, $_ for sort { -s $b <=> -s $a } @files;
  for my $batch (@batches) {
    open my $lines, '-|', 'bash', '-c', $script, $shell_reducer, @$batch or die "shfmt: $!\n";
    push @running, [$lines, $batch];
  }
  my $open = IO::Select->new(map { $_->[0] } @running);
  my %text;
  while (my @ready = $open->can_read) {
    for my $lines (@ready) {
      $open->remove($lines) unless sysread $lines, $text{$lines}, 1 << 20, length($text{$lines} // '');
    }
  }
  for (@running) {
    my ($lines, $batch) = @$_;
    my @found = map { JSON::PP->new->allow_nonref->decode($_) } split /\n/, $text{$lines};
    close $lines or die "shfmt or jq failed\n";
    die "shfmt answered for too few files\n" unless @found == @$batch;
    @trees{@$batch} = @found;
  }
  return %trees;
}

sub shell_names {
  my ($node, $name) = @_;
  return 0 unless ref $node;
  return 1 if @$node > 1 && !ref $node->[0] && ($node->[0] // '') eq 'var' && !ref $node->[1] && $node->[1] eq $name;
  shell_names($_, $name) and return 1 for @$node;
  return 0;
}

sub shell_values {
  my ($parts, $at) = @_;
  my @values = ('');
  for my $part (@$parts) {
    my ($kind, $what, $more) = @$part;
    my @next;
    if ($kind eq 'bare') {
      (my $text = $what) =~ s/\\(.)/$1/gs;
      @next = ($text);
    } elsif ($kind eq 'text') {
      @next = ($what);
    } elsif ($kind eq 'quoted') {
      @next = shell_values($what, $at);
    } elsif ($kind eq 'var') {
      @next = $what eq '0' ? $at->{start} : $what eq 'BASH_SOURCE' ? ($at->{file}, $at->{start}) : $what eq 'PWD' ? $at->{app}
        : keys %{ $at->{vars}{$what} // {} };
      if ($more) {
        my $trim = @$more == 1 && $more->[0][0] eq 'bare' ? $more->[0][1] : '';
        @next = $trim eq '/*' ? map({ dirname($_) } @next) : $trim eq '*/' ? map({ basename($_) } @next)
          : (@next, shell_values($more, $at));
      }
    } elsif ($kind eq 'run') {
      @next = shell_answers($what, $at);
    }
    my %joined;
    for my $left (@values) {
      $joined{ $left . $_ } = 1 for @next;
    }
    @values = sort keys %joined;
    splice @values, 256 if @values > 256;
  }
  return grep { length $_ && length $_ < 1024 && !/[\n\0]/ } @values;
}

sub shell_answers {
  my ($calls, $at) = @_;
  my $folder;
  for my $call (@$calls) {
    my ($name, @words) = map { [$_, @$_ == 1 && $_->[0][0] eq 'bare' ? $_->[0][1] : ''] } @$call;
    ($name, @words) = @words if $name && $name->[1] =~ /\A(?:command|builtin)\z/;
    next unless $name;
    my ($last) = map { $_->[0] } grep { $_->[1] !~ /\A-/ } reverse @words;
    if ($name->[1] eq 'cd') {
      $folder = $last;
    } elsif ($name->[1] eq 'pwd') {
      return $folder ? map({ shell_full($_, $at) } shell_values($folder, $at)) : $at->{app};
    } elsif ($name->[1] eq 'git') {
      return $at->{top} if grep { $_->[1] eq '--show-toplevel' } @words;
    } elsif ($last && $name->[1] =~ /\A(?:dirname|basename|realpath|readlink)\z/) {
      my @values = shell_values($last, $at);
      return $name->[1] eq 'dirname' ? map({ dirname($_) } @values) : $name->[1] eq 'basename' ? map({ basename($_) } @values) : @values;
    }
  }
  return;
}

sub shell_full {
  my ($path, $at) = @_;
  return $path =~ m{\A/} ? $path : map { "$_/$path" } @{ $at->{folders} };
}

sub shell_reads {
  my ($tree, $text, $file, $start, $app, $top) = @_;
  my %folders = map { $_ => 1 } $app, dirname($file), $start;
  my $entry = $start eq dirname($file) ? $file : "$start/entry";
  my $at = { file => $file, start => $entry, app => $app, top => $top, vars => {}, folders => [sort keys %folders] };
  my %saw = (var => [], run => [], send => [], call => []);
  push @{ $saw{ $_->[0] } }, [@$_[1, 2]] for @$tree;
  my %args;
  for my $call (@{ $saw{call} }) {
    my @words = @{ $call->[1] };
    push @{ $args{ $_ + 1 } }, $words[$_] for 0 .. $#words;
  }
  for (1 .. 3) {
    for my $var (@{ $saw{var} }) {
      my ($name, $word) = @$var;
      next if keys %{ $at->{vars}{$name} // {} } > 256;
      $at->{vars}{$name}{$_} = 1 for shell_values($word, $at);
    }
  }
  for my $run (@{ $saw{run} }) {
    my ($name, $words) = @$run;
    next unless ($name // '') =~ /\A(?:cd|pushd)\z/;
    $folders{$_} = 1 for grep { -d $_ } map { shell_full($_, $at) } shell_values($words->[-1], $at);
  }
  $at->{folders} = [sort keys %folders];
  my $files = sub {
    return grep { -f $_ } map { shell_full($_, $at) } grep { m{/|\A\.env} } shell_values($_[0], $at);
  };
  my (@sourced, @named, @given);
  for my $run (@{ $saw{run} }) {
    my ($name, $words) = @$run;
    if (($name // '') =~ /\A(?:source|\.)\z/) {
      local @{ $at->{vars} }{1 .. 9} = map { my $given = $args{$_} // []; +{ map { $_ => 1 } map { shell_values($_, $at) } @$given } } 1 .. 9;
      push @sourced, grep { -f $_ } map { shell_full($_, $at) } map { /[*?\[]/ ? bsd_glob($_) : $_ } shell_values($words->[0], $at);
    } else {
      push @named, map { $files->($_) } @$words;
      next if ($name // '') =~ /\A(?:cd|pushd|mkdir|rmdir|rm|touch|chmod|chown|test|\[|echo|printf)\z/;
      my @full = map { shell_full($_, $at) } grep { m{/} } map { shell_values($_, $at) } @$words;
      push @given, map { /[*?\[]/ ? bsd_glob($_) : -d $_ ? $_ : () } grep { index($_, "$top/") == 0 } @full;
    }
  }
  for my $send (@{ $saw{send} }) {
    my ($offset, $word) = @$send;
    push @named, $files->($word) if substr($text, $offset // 0, 2) =~ /\A<(?!<)/;
  }
  push @sourced, grep { -f $_ } map { shell_full($_, $at) } $text =~ m{^\s*#\s*shellcheck\s+source=(\S+)}mg;
  return (\@sourced, \@named, \@given);
}

1;
