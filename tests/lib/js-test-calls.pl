use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";

my $ident = qr/[A-Za-z_\$][\w\$]*/;
my $hooks = qr/beforeEach|afterEach|beforeAll|afterAll|aroundEach|aroundAll|before|after/;
my $write = qr/\s*=(?![=>])/;
my $task_write = qr/task\s*\??\.\s*(?:fails|mode)$write/;
my %marks = (
  first => [
    qr/skip|only|todo|skipIf|runIf|fails|failing|$task_write/,
    qr/skip|only|todo|skipIf|runIf|fails|failing/, qr/(?!)/,
  ],
  all => [
    qr/skip|fixme|fail|only|todo|skipIf|runIf|fails|failing|expectedStatus$write|$task_write/,
    qr/skip|fixme|fail|only|todo|skipIf|runIf|fails|failing/, qr/slow|setTimeout/,
  ],
  task => [qr/(?:fails|mode)$write/, qr/(?!)/, qr/(?!)/],
);
$marks{shared} = $marks{all};
my $flag = qr/["\x27`]?(?:skip|only|todo|fails)["\x27`]?/;
my $members = qr/skip|only|todo|skipIf|runIf|fails|failing|fixme|fail|each|for|concurrent|sequential|serial|parallel|shuffle|describe|test|it|suite|step|use|extend|override|scoped|configure|info|slow|setTimeout|$hooks/;
my $spec_file = qr{\.(?:test|spec)\.(?:[cm]?[jt]s|[jt]sx)\z|/test-[^/]*\.[cm]?js\z|/tests/.*\.(?:[cm]?[jt]s|[jt]sx)\z};
my $context_types = qr/TestInfo|TestStepInfo|TestContext|TaskContext/;

sub split_args {
  my ($text, $at) = @_;
  my ($depth, $start, @args) = (1, $at);
  while ($depth > 0 && $at < length $text) {
    my $c = substr($text, $at++, 1);
    if ($c =~ /[\[{(]/) {
      $depth++;
    } elsif ($c =~ /[\]})]/) {
      $depth--;
    } elsif ($c eq ',' && $depth == 1) {
      push @args, [$start, $at - 1 - $start];
      $start = $at;
    }
  }
  push @args, [$start, $at - 1 - $start] if $depth == 0;
  return @args;
}

sub close_of {
  my ($blank, $open) = @_;
  my @args = split_args($blank, $open + 1);
  return -1 unless @args;
  return $args[-1][0] + $args[-1][1];
}

sub function_at {
  my ($blank, $at, $limit) = @_;
  my $rest = substr($blank, $at, $limit - $at);
  my ($open, $plain);
  if ($rest =~ /\A\s*(?:async\s+)?function\b\s*\*?\s*$ident?\s*(?:<[^>()]*>\s*)?\(/) {
    ($open, $plain) = ($at + $+[0] - 1, 1);
  } elsif ($rest =~ /\A\s*(?:async\s+)?($ident)\s*=>/) {
    my $from = $at + $-[1];
    return ([[$from, length $1]], body_end($blank, $at + $+[0], $limit));
  } elsif ($rest =~ /\A\s*(?:async\s*)?(?:<[^>()]*>\s*)?\(/) {
    $open = $at + $+[0] - 1;
  } else {
    return;
  }
  my $close = close_of($blank, $open);
  return if $close < 0;
  my $after = substr($blank, $close + 1, $limit - $close - 1);
  my $body;
  if ($plain) {
    return unless $after =~ /\A\s*(?::[^{]*?)?(?=\{)/;
    $body = $close + 1 + $+[0];
  } else {
    return unless $after =~ /\A\s*(?::[^=]*?)?=>/;
    $body = $close + 1 + $+[0];
  }
  my @params = grep { substr($blank, $_->[0], $_->[1]) =~ /\S/ } split_args($blank, $open + 1);
  return (\@params, body_end($blank, $body, $limit));
}

sub body_end {
  my ($blank, $at, $limit) = @_;
  my $rest = substr($blank, $at, $limit - $at);
  return $limit unless $rest =~ /\A\s*\{/;
  my $close = close_of($blank, $at + $+[0] - 1);
  return $close < 0 ? $limit : $close + 1;
}

my (%seen, @queue, @prefixes, @tests, $blank, $text, $path, @spans, @pending, @calls);
my $positive = qr/[1-9][0-9_]*/;
my $generic = qr/<(?:[^<>()]|<[^<>()]*>)*>/;

sub in_test {
  my ($at) = @_;
  return grep { $_->[0] <= $at && $at < $_->[1] } @spans;
}

sub report {
  my ($kind, $at) = @_;
  my $line = line_at($text, $at);
  print "$kind $path:$line\n" unless $seen{"$kind $line"}++;
}

sub subject {
  my ($re, $marks, $from, $to) = @_;
  my $key = "$re $marks $from $to";
  return if $seen{"subject $key"}++;
  push @queue, [$re, $marks, $from, $to];
}

sub pattern {
  my ($open, $marks, $from, $to) = @_;
  my $close = close_of($blank, $open);
  return if $close < 0;
  for my $entry (split_args($blank, $open + 1)) {
    my ($at, $size) = @$entry;
    my $raw = substr($text, $at, $size);
    if ($raw =~ /\A(\s*)(?:\[\s*)?(["\x27`]?)([\w\$]+)\2\s*\]?\s*(?::\s*(\{|$ident))?/) {
      my ($lead, $key, $alias, $keys, $limits) = (length $1, $3, $4, @{ $marks{$marks} }[1, 2]);
      report(skip => $at + $lead) if $key =~ /\A(?:$keys)\z/;
      report(limit => $at + $lead) if $key =~ /\A(?:$limits)\z/;
      if ($key eq 'task' && $marks ne 'task' && (!defined $alias || $alias ne '{')) {
        my $name = $alias // 'task';
        subject(qr/\Q$name\E/, 'task', $from, $to);
      }
    }
  }
}

sub param_subjects {
  my ($params, $from, $to, @kinds) = @_;
  for my $k (0 .. $#$params) {
    next unless defined $kinds[$k];
    my ($at, $size) = @{ $params->[$k] };
    my $body = substr($blank, $at, $size);
    if ($body =~ /\A\s*\{/) {
      pattern($at + $+[0] - 1, $kinds[$k], $from, $to);
    } elsif ($body =~ /\A\s*($ident)/) {
      subject(qr/\Q$1\E/, $kinds[$k], $from, $to);
    }
  }
}

sub run_subject {
  my ($re, $kind, $from, $to) = @_;
  my ($member, undef, $limits) = @{ $marks{$kind} };
  my $code = substr($blank, $from, $to - $from);
  my $ref = qr/(?<![\w\$.])(?:\(\s*$re(?:\s*!)?(?:\s+as\s+[^()]*?)?\s*\)|$re)\s*!?/;
  while ($code =~ /$ref\s*\??\.\s*(?:$member)(?![\w\$])/g) {
    report(skip => $from + $-[0]);
  }
  while ($code =~ /$ref\s*\??\.\s*($limits)(?![\w\$])(\s*\()?/g) {
    my ($start, $name, $open) = ($from + $-[0], $1, defined $2 ? $from + $+[0] - 1 : -1);
    my ($arg) = $name eq 'setTimeout' && $open >= 0 ? split_args($blank, $open + 1) : ();
    next if $kind ne 'shared' && $arg && substr($text, $arg->[0], $arg->[1]) =~ /\A\s*$positive\s*\z/ && in_test($start);
    report(limit => $start);
  }
  my $target = qr/(?:this|$ident)(?:\s*\.\s*$ident)*/;
  while ($code =~ /(?<![\w\$.])($target)\s*(?::[^=;{},\n]*?)?=(?![=>])\s*$ref(?:\s+as\s+[\w\$.<>\[\]]+)?\s*(?=[;\n,)}]|\z)/g) {
    my ($name, $at) = ($1, $from + $-[1]);
    my $local = $name !~ /\./ && substr($blank, 0, $at) =~ /\b(?:const|let|var)\s+\z/;
    my $parts = join '\s*\.\s*', map { quotemeta } split /\s*\.\s*/, $name;
    subject(qr/$parts/, $kind, $local ? ($from, $to) : (0, length $blank));
  }
}

sub callback {
  my ($at, $size) = @_;
  my ($params) = function_at($blank, $at, $at + $size);
  return $params && ($at, $at + $size, $params);
}

sub entries_check {
  my ($open, $group) = @_;
  for my $entry (split_args($blank, $open + 1)) {
    my ($at, $size) = @$entry;
    my $body = substr($text, $at, $size);
    if ($body =~ /\A(\s*)(?:\[\s*)?["\x27`]?timeout["\x27`]?(?:\s*\])?\s*(?::\s*(.*?))?\s*\z/s) {
      my ($lead, $value) = (length $1, $2 // '');
      report(limit => $at + $lead) if $group || $value !~ /\A$positive\z/;
      next;
    }
    if ($body =~ /\A(\s*)["\x27`]?annotation["\x27`]?\s*(?::(.*))?\z/s) {
      my ($lead, $value) = (length $1, $2 // '');
      report(skip => $at + $lead) if $value !~ /\A\s*[\[{]/
        || $value =~ /\btype["\x27`]?\s*:(?:\s*["\x27`](?:skip|fixme|fail)["\x27`]|(?!\s*["\x27`]))/;
      report(limit => $at + $lead) if $value =~ /\btype["\x27`]?\s*:\s*["\x27`]slow["\x27`]/;
      next;
    }
    next unless $body =~ /\A(\s*)$flag\s*(?::\s*(.*?))?\s*\z/s;
    next if defined $2 && $2 eq 'false';
    report(skip => $at + length $1);
  }
}

sub fixtures {
  my ($open) = @_;
  for my $entry (split_args($blank, $open + 1)) {
    my ($at, $size) = @$entry;
    next unless substr($blank, $at, $size) =~ /\A\s*["\x27`]?[\w\$]+["\x27`]?\s*:\s*/;
    my ($from, $to, $params) = callback($at + $+[0], $size - $+[0]);
    param_subjects($params, $from, $to, 'first', undef, 'shared') if $params;
  }
}

sub lone_marks {
  return unless "/$path" =~ $spec_file;
  while ($blank =~ /(?<![\w\$.])(?:xit|xtest|xspecify|xdescribe|xcontext|fdescribe|fit)\s*\(/g) {
    report(skip => $-[0]);
  }
}

sub chained_limit {
  my ($start, $single, $end) = @_;
  while (substr($blank, $end) =~ /\A\s*\.\s*(\w+)\s*\(/) {
    my ($name, $open) = ($1, $end + $+[0] - 1);
    my $close = close_of($blank, $open);
    return if $close < 0;
    my $value = substr($text, $open + 1, $close - $open - 1);
    report(limit => $start) if $name eq 'timeout' && !($single && $value =~ /\A\s*$positive\s*\z/);
    $end = $close + 1;
  }
}

sub own_marks {
  while ($blank =~ /(?<![\w\$.])this\s*\.\s*(skip|timeout)\s*\(/g) {
    my ($name, $start, $open) = ($1, $-[0], $+[0] - 1);
    my ($call) = sort { $a->[1] - $a->[0] <=> $b->[1] - $b->[0] } grep { $_->[0] <= $start && $start < $_->[1] } @calls;
    my $close = close_of($blank, $open);
    next unless $call && $close >= 0;
    my $value = substr($text, $open + 1, $close - $open - 1);
    if ($name eq 'skip') {
      report(skip => $start);
    } elsif ($value =~ /\S/) {
      report(limit => $start) unless $call->[2] && $value =~ /\A\s*$positive\s*\z/;
    }
  }
}

sub calls {
  my $pre = join '|', map { quotemeta } @prefixes;
  my $names_re = join '|', map { quotemeta } @tests;
  my $call = qr/(?<![\w\$.])(?:(?:$pre)\s*\.\s*)?((?:$names_re)(?:\s*\.\s*(?:$members)\b)*|$hooks)\s*(?:$generic\s*)?(`[^`]*`\s*)?\(/;
  my %names;
  while ($blank =~ /$call/g) {
    my ($chain, $tagged, $open, $start) = ($1, defined $2, $+[0] - 1, $-[0]);
    my $resume = pos $blank;
    report(skip => $start) if $chain =~ /\.\s*(?:skip|only|todo|skipIf|runIf|fails|failing|fixme|fail)\s*\z/
      || $chain =~ /\.\s*(?:skip|only|todo|skipIf|runIf|fails|failing|fixme|fail)\s*\./;
    my ($last) = $chain =~ /(\w+)\s*\z/;
    if ($chain =~ /\.\s*slow\s*\z/) {
      report(limit => $start);
    } elsif ($chain =~ /\.\s*setTimeout\s*\z/) {
      my ($arg) = split_args($blank, $open + 1);
      push @pending, [$start, ($arg && substr($text, $arg->[0], $arg->[1]) =~ /\A\s*$positive\s*\z/) ? 1 : 0];
    }
    my $kind = $tagged ? 'each' : '';
    if (!$tagged && $last =~ /\A(?:for|each)\z/) {
      my $close = close_of($blank, $open);
      if ($close >= 0 && substr($blank, $close + 1) =~ /\A\s*\(/) {
        ($open, $kind) = ($close + $+[0], $last);
      }
    }
    pos($blank) = $resume;
    next if $last =~ /\A(?:extend|override|scoped)\z/;
    my @args = split_args($blank, $open + 1);
    my @bodies = map { substr($text, $_->[0], $_->[1]) } @args;
    my $hook = $chain =~ /\A(?:$hooks)\z/ || $last =~ /\A(?:$hooks)\z/;
    my (%fn, $fn, @span);
    for my $i (0 .. $#args) {
      my ($from, $to, $params) = callback(@{ $args[$i] });
      next unless $params;
      $fn{$i} = 1;
      $fn //= $i;
      next unless $i == $fn;
      @span = ($from, $to);
      my @kinds = $kind eq 'for' ? (undef, 'all') : $kind eq 'each' ? () : ($hook ? ('first', 'shared') : ('first', 'all'));
      param_subjects($params, $from, $to, @kinds);
      my $first = $params->[0];
      if (!$kind && $first && substr($blank, $first->[0], $first->[1]) =~ /\A\s*($ident)\s*(?::|\z)/) {
        $names{$1} = 1;
      }
    }
    my $setup = $last =~ /\A(?:use|step)\z/;
    my $group = $chain =~ /\b(?:describe|suite)\b/;
    my $single = !$group && !$hook && !$setup;
    push @calls, [@span, $single] if @span;
    if (@args && defined $fn) {
      my $end = $args[-1][0] + $args[-1][1] + 1;
      chained_limit($start, $single, $end);
    }
    for my $i (0 .. $#args) {
      entries_check($args[$i][0] + $+[0] - 1, $group) if $bodies[$i] =~ /\A\s*\{/;
    }
    if ($hook && defined $fn) {
      for my $i ($fn + 1 .. $#args) {
        next if $bodies[$i] =~ /\A\s*\{/ || ($bodies[$i] =~ /\A\s*$positive\s*\z/ && !$group);
        report(limit => $args[$i][0] + length $1) if $bodies[$i] =~ /\A(\s*)\S/;
      }
    }
    next if $hook || $setup;
    if (@bodies > 1 && $bodies[-1] !~ /\S/) {
      pop @bodies;
      pop @args;
    }
    report(skip => $start) if !$group && @bodies == 1 && "/$path" =~ $spec_file
      && $bodies[0] =~ /\A\s*(["\x27`])(?:[^\\]|\\.)*?\1\s*\z/s;
    push @spans, [@span] if @span && !$group;
    my $lone = qr/\A(\s*)[\w\$.]+\s*\z/;
    if (defined $fn) {
      for my $i (1 .. $fn - 1) {
        report(limit => $args[$i][0] + length $1) if $bodies[$i] =~ $lone;
      }
    }
    if (@args >= 3 && $bodies[2] =~ /\A(\s*)\S/ && !$fn{2}) {
      my $lead = length $1;
      my $bare = $bodies[2] =~ $lone && !$fn{1};
      unless ($bodies[2] =~ /\A\s*\{/ || $bare || ($bodies[2] =~ /\A\s*$positive\s*\z/ && !$group)) {
        report(limit => $args[2][0] + $lead);
      }
    }
  }
  while ($blank =~ /\.\s*(extend|override|scoped|use)\b/g) {
    my ($member, $resume) = ($1, pos $blank);
    my $open = after_generic($blank, $resume);
    pos($blank) = $resume;
    next unless substr($blank, $open, 1) eq '(';
    my @args = split_args($blank, $open + 1);
    for my $arg (@args) {
      my $body = substr($blank, $arg->[0], $arg->[1]);
      if ($body =~ /\A\s*\{/) {
        fixtures($arg->[0] + $+[0] - 1);
      } elsif ($member ne 'use') {
        my ($from, $to, $params) = callback(@$arg);
        param_subjects($params, $from, $to, 'first', undef, 'shared') if $params;
      }
    }
  }
  return keys %names;
}

sub after_generic {
  my ($blank, $at) = @_;
  $at++ while substr($blank, $at, 1) =~ /\s/;
  return $at unless substr($blank, $at, 1) eq '<';
  my $depth = 0;
  while ($at < length $blank) {
    my $c = substr($blank, $at, 1);
    $depth++ if $c eq '<';
    $depth-- if $c eq '>';
    $at++;
    last if $depth == 0;
  }
  $at++ while substr($blank, $at, 1) =~ /\s/;
  return $at;
}

for my $file (@ARGV) {
  $path = $file;
  open my $fh, '<', $path or die "$path: $!\n";
  $text = do { local $/; <$fh> };
  close $fh;
  (undef, $blank) = slash_scan($text, 0, $path);
  %seen = ();
  @queue = ();
  @spans = ();
  @pending = ();
  @calls = ();
  @prefixes = qw(t c ctx context);
  @tests = qw(test it specify describe suite);
  while (1) {
    my %known = map { $_ => 1 } @tests;
    my $names_re = join '|', map { quotemeta } @tests;
    my @new;
    while ($blank =~ /\b(?:$names_re)\s+as\s+($ident)/g) {
      push @new, $1 unless $known{$1}++;
    }
    while ($blank =~ /\b(?:const|let|var)\s+($ident)\s*(?::[^=;]*?)?=(?![=>])\s*(?:await\s+)?(?:$names_re)\b(?:[^;\n]*?|(?:\s*\.\s*$ident)*\s*)\.\s*(?:extend|override|scoped)\b/g) {
      push @new, $1 unless $known{$1}++;
    }
    last unless @new;
    push @tests, @new;
  }
  while (1) {
    my %known = map { $_ => 1 } @prefixes;
    my @new = grep { !$known{$_} } calls();
    last unless @new;
    push @prefixes, @new;
  }
  lone_marks();
  own_marks();
  for my $check (@pending) {
    my ($start, $plain) = @$check;
    report(limit => $start) unless $plain && in_test($start);
  }
  my $names_re = join '|', map { quotemeta } @tests;
  subject(qr/(?:$names_re)\s*\.\s*info\s*\(\s*\)/, 'all', 0, length $blank);
  while ($blank =~ /(?<![\w\$.])($ident)\s*\??\s*:\s*(?:$context_types)\b/g) {
    subject(qr/(?:this\s*\.\s*)?\Q$1\E/, 'all', 0, length $blank);
  }
  while (my $next = shift @queue) {
    run_subject(@$next);
  }
}
