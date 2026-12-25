use strict;
use warnings;
use FindBin;
use IPC::Open3;
use JSON::PP;
require "$FindBin::Bin/../../bin/lib/toml.pl";

my $flag = qr/\A--timeout(?:=|\z)/;
my $hint = qr/--timeout\b|\s-t[\s=\d]/;
my $mocha = qr/_?mocha(?:\.js)?|ts-mocha|electron-mocha|mochapack/;
my $runner = qr/py\.test|pytest|vitest|jest|ava|borp|$mocha/;
my $named = qr/(?<![\w.-])(?:$runner|playwright|bun)(?![\w-])/;
my $manager = qr/npm|yarn|pnpm|bun|turbo|lerna|nx|hatch/;
my $valued = qr/\A(?:-w|--workspace|--prefix|-C|--dir|--cwd|--filter|-F|-e|--env|--include|--exclude|--from|-j|--jobs)\z/;
my (%found, %scripts, %tests);

sub shell_tree {
  my ($code) = @_;
  open my $unread, '>', '/dev/null' or die "/dev/null: $!\n";
  my $pid = open3(my $in, my $out, '>&' . fileno $unread, 'shfmt', '-ln', 'bash', '--to-json');
  local $SIG{PIPE} = 'IGNORE';
  binmode $in, ':utf8';
  print $in $code;
  close $in;
  my $json = do { local $/; <$out> };
  close $out;
  waitpid($pid, 0);
  return if $? != 0 || !defined $json;
  return eval { JSON::PP->new->utf8->max_depth(4096)->decode($json) };
}

sub nodes {
  my ($node, $visit) = @_;
  if (ref $node eq 'HASH') {
    $visit->($node);
    nodes($node->{$_}, $visit) for sort keys %$node;
  } elsif (ref $node eq 'ARRAY') {
    nodes($_, $visit) for @$node;
  }
}

sub words {
  my ($word, $vars, $depth) = @_;
  my ($text, @extra) = ('');
  my $line = $word->{Pos}{Line} // 1;
  my @parts = @{ $word->{Parts} // [] };
  while (my $part = shift @parts) {
    my $type = $part->{Type} // '';
    if ($type eq 'DblQuoted') {
      unshift @parts, @{ $part->{Parts} // [] };
    } elsif ($type eq 'ParamExp') {
      my $name = $part->{Param}{Value} // '';
      push @extra, map { words($_, $vars, $depth + 1) } @{ $vars->{$name} // [] } if $depth < 4;
    } elsif ($type eq 'CmdSubst') {
      nodes($part->{Stmts}, sub {
        push @extra, map { words($_, $vars, $depth + 1) } @{ $_[0]{Args} // [] } if ($_[0]{Type} // '') eq 'CallExpr';
      });
    } else {
      $text .= $part->{Value} // '';
    }
  }
  return ((length $text ? [$text, $line] : ()), @extra);
}

sub script_called {
  my @words = @_;
  while (defined(my $word = shift @words)) {
    if ($word =~ /\A-/) {
      shift @words if $word =~ $valued;
    } elsif ($word eq 'workspace') {
      shift @words;
    } elsif ($word !~ /\A(?:run|run-script|workspaces|foreach)\z/) {
      return $word;
    }
  }
  return '';
}

sub script_tests {
  my ($name) = @_;
  return 0 unless defined $scripts{$name} && !ref $scripts{$name};
  return $tests{$name} if defined $tests{$name};
  $tests{$name} = 0;
  my $tree = shell_tree($scripts{$name}) or return 0;
  my $runs = 0;
  nodes($tree, sub {
    my ($node) = @_;
    return unless ($node->{Type} // '') eq 'CallExpr';
    $runs = 1 if runs_tests(map { words($_, {}, 0) } @{ $node->{Args} // [] });
  });
  return $tests{$name} = $runs;
}

sub tox_tests {
  my ($own, @passed) = split /(?:\A| )--(?: |\z)/, join(' ', @_), -1;
  return 0 unless @passed;
  return $own !~ /(?:\A| )-e[ ]?(\S+)/ || $1 =~ /\A(?:py|test|unit|integration|e2e)/;
}

sub runs_tests {
  my @names = map { $_->[0] =~ s{.*/}{}r } @_;
  return 0 if "@names" =~ /(?:\A| )(?:pip3?|uv|poetry|npm|pnpm|yarn|bun)(?: -\S+)* (?:install|add|i|ci)(?: |\z)/;
  for my $k (0 .. $#names) {
    next if $names[0] eq 'kubectl' && $_[$k][0] =~ m{\A[\w.-]+/[\w.-]+\z};
    return 1 if $names[$k] eq 'tox' && tox_tests(@names[$k + 1 .. $#names]);
    return 1 if $names[$k] =~ /\A$runner(?:\@.*)?\z/;
    return 1 if $names[$k] =~ /\Atap(?:\@.*)?\z/ && $names[0] ne 'brew';
    my $next = $names[$k + 1] // '';
    $next = $names[$k + 2] // '' if $next eq 'run';
    return 1 if $names[$k] =~ /\Aplaywright(?:\@.*)?\z/ && $next eq 'test';
    next unless $names[$k] =~ /\A$manager\z/;
    my $script = script_called(map { $_->[0] } @_[$k + 1 .. $#_]);
    $script =~ s/\A.*:// if $names[$k] eq 'nx';
    return 1 if $script =~ /\At(?:est)?\z/;
    return 1 if defined $scripts{$script} ? script_tests($script) : $script =~ /\Atest\b/;
  }
  return 0;
}

sub mocha_limit {
  my ($value, @before) = @_;
  return 0 unless $value =~ /\A-t[ =]?\d+(?:ms|s|m|h)?\z/;
  return grep { $_->[0] =~ m{(?:\A|/)$mocha(?:\@.*)?\z} } @before;
}

sub command_lines {
  my ($code, $first, $level) = @_;
  my $tree = shell_tree($code);
  if (!$tree) {
    my @lines = split /\n/, $code, -1;
    $found{ $first + $_ } = 1 for grep { $lines[$_] =~ /--timeout\b/ && $lines[$_] =~ $named } 0 .. $#lines;
    return;
  }
  my %vars;
  nodes($tree, sub {
    my ($node) = @_;
    my $name = ref $node->{Name} eq 'HASH' ? $node->{Name}{Value} : undef;
    return unless defined $name && (ref $node->{Value} eq 'HASH' || ref $node->{Array} eq 'HASH');
    my @values = $node->{Array} ? map { $_->{Value} // () } @{ $node->{Array}{Elems} // [] } : $node->{Value};
    push @{ $vars{$name} }, @values;
    return unless $name eq 'PYTEST_ADDOPTS';
    $found{ $first + $_->[1] - 1 } = 1 for grep { $_->[0] =~ /(?:\A|\s)--timeout\b/ } map { words($_, {}, 0) } @values;
  });
  nodes($tree, sub {
    my ($node) = @_;
    return unless ($node->{Type} // '') eq 'CallExpr';
    my @words = map { words($_, \%vars, 0) } @{ $node->{Args} // [] };
    for my $k (0 .. $#words) {
      my ($text, $line) = @{ $words[$k] };
      if ($text =~ /\s/ && $text =~ $hint && $level < 3) {
        command_lines($text, $first + $line - 1, $level + 1);
      } elsif ($text =~ $flag && runs_tests(@words[0 .. $k])) {
        $found{ $first + $line - 1 } = 1;
      } elsif (mocha_limit($text eq '-t' && $k < $#words ? "-t $words[$k + 1][0]" : $text, @words[0 .. $k])) {
        $found{ $first + $line - 1 } = 1;
      }
    }
  });
}

sub package_lines {
  my ($text) = @_;
  my $package = eval { JSON::PP->new->utf8(0)->decode($text) };
  %scripts = %{ $package->{scripts} } if ref $package eq 'HASH' && ref $package->{scripts} eq 'HASH';
  while ($text =~ /"((?:[^"\\]|\\.)*)"/gs) {
    my ($raw, $at) = ($1, $-[0]);
    next unless $raw =~ $hint;
    my $code = eval { JSON::PP->new->allow_nonref->decode(qq("$raw")) } // next;
    my $line = (substr($text, 0, $at) =~ tr/\n//) + 1;
    my %kept = %found;
    %found = ();
    command_lines($code, $line, 0);
    %found = (%kept, %found ? ($line => 1) : ());
  }
}

sub settings_lines {
  my ($file) = @_;
  my @entries = grep { $_->{type} eq 'string' } toml_file($file);
  while (my $entry = shift @entries) {
    my @path = @{ $entry->{path} };
    my @group = ($entry);
    if ($path[-1] eq '[]') {
      push @group, shift @entries while @entries && "@{ $entries[0]{path} }" eq "@path";
    }
    for my $one (grep { $_->{value} =~ /--timeout\b/ } @group) {
      my $before = (split /--timeout\b/, $one->{value})[0] // '';
      my $line = $one->{line} + ($before =~ tr/\n//);
      if (grep { $_ eq 'addopts' } @path) {
        $found{$line} = 1;
      } elsif (@group > 1 && $one->{value} =~ $flag) {
        my @before;
        for (@group) {
          push @before, [$_->{value}];
          last if $_ == $one;
        }
        $found{$line} = 1 if runs_tests(@before);
      } else {
        command_lines($one->{value}, $one->{line}, 0);
      }
    }
  }
}

sub ini_lines {
  my @lines = split /\n/, $_[0], -1;
  my $section = '';
  my $next = 0;
  while ($next < @lines) {
    my $k = $next++;
    my $line = $lines[$k];
    $section = $1 if $line =~ /\A\s*\[\s*([^\]]*?)\s*\]/;
    if ($section !~ /\A(?:tool:)?pytest\z/) {
      $line .= "\n" . $lines[$next++] while $line =~ /\\\z/ && $next < @lines;
    }
    next unless $line =~ /--timeout\b/;
    if ($section =~ /\A(?:tool:)?pytest\z/) {
      $found{ $k + 1 } = 1;
    } else {
      command_lines($line =~ s/\A\s*[\w.-]+\s*=\s*(?=\S)//r =~ s/\\\z//r, $k + 1, 0);
    }
  }
}

my ($file) = @ARGV;
open my $fh, '<:encoding(UTF-8)', $file or die "$file: $!\n";
my $text = do { local $/; <$fh> } // '';
close $fh;
exit unless $text =~ $hint;
if ($file =~ /(?:\A|\/)package\.json\z/) {
  package_lines($text);
} elsif ($file =~ /\.toml\z/) {
  settings_lines($file);
} elsif ($file =~ /\.(?:ini|cfg)\z/) {
  ini_lines($text);
} elsif ($text =~ /\A#!.*\b(?:ba|z)?sh\b/ || $file =~ /\.(?:ba)?sh\z/ || ($text !~ /\A#!/ && $file !~ /\.[^\/]+\z/)) {
  command_lines($text, 1, 0);
} else {
  my @lines = split /\n/, $text, -1;
  $found{ $_ + 1 } = 1 for grep { $lines[$_] =~ /--timeout\b/ && $lines[$_] =~ $named } 0 .. $#lines;
}
print "$_\n" for sort { $a <=> $b } keys %found;
