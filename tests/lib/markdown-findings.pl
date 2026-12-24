use strict;
use warnings;
use Digest::SHA qw(sha256_hex);
use Encode qw(decode);

(my $phrases = $ENV{BACKWARD}) =~ s/ /\\s+/g;
my $backward = qr/$phrases/i;
my $narrative = qr/$ENV{NARRATIVE}/i;
my $stamp_line = qr/\n<!-- audited: [0-9a-f]{12} -->\s*\z/;

sub read_text {
  my ($path) = @_;
  open my $fh, '<', $path or return '';
  local $/;
  my $text = <$fh>;
  return defined $text ? $text : '';
}

sub front_end {
  my @lines = @_;
  return undef unless @lines && $lines[0] eq '---';
  my ($end) = grep { $lines[$_] eq '---' } 1 .. $#lines;
  return $end;
}

sub backward_findings {
  my ($path, @lines) = @_;
  my @blocks;
  for my $n (1 .. @lines) {
    my $line = $lines[$n - 1];
    if (!@blocks || $line =~ /^\s*(?:$|#|\||[-*+]\s|\d+[.)]\s)/) {
      push @blocks, [$n, $line];
    } else {
      $blocks[-1][1] .= "\n$line";
    }
  }
  for my $block (@blocks) {
    my ($first, $text) = @$block;
    while ($text =~ /$backward/g) {
      my ($start, $end) = ($-[0], $+[0]);
      (my $words = substr($text, $start, $end - $start)) =~ s/\s+/ /g;
      my $n = $first + (substr($text, 0, $start) =~ tr/\n//);
      print "$path:$n: backward-facing wording (\"$words\"); state what is true now\n";
    }
  }
}

sub check_markdown {
  my ($path, $text, $max_lines, $max_chars, $rule) = @_;
  (my $body = $text) =~ s/$stamp_line/\n/;
  my $lines = ($body =~ tr/\n//);
  my $chars = length decode('UTF-8', $body);
  my @lines = split /\n/, $text;
  my $end = $rule ? front_end(@lines) : undef;
  $lines -= $end + 1 if defined $end && paths_only(@lines);
  print "$path: $lines lines (cap $max_lines)\n" if $lines > $max_lines;
  print "$path: $chars characters (cap $max_chars)\n" if $chars > $max_chars;
  my @shown = @lines;
  splice @shown, 0, $end + 1 if defined $end;
  my ($lead) = grep { !/^[[:space:]]*$/ } @shown;
  print "$path: does not lead with an H1\n"
    unless defined $lead && substr($lead, 0, 2) eq '# ';
  my ($fence, @prose) = ('');
  for my $line (@shown) {
    if ($fence ne '') {
      $fence = '' if $line =~ /^\s{0,3}(`{3,}|~{3,})\s*$/
        && substr($1, 0, 1) eq substr($fence, 0, 1) && length($1) >= length($fence);
      next;
    }
    if ($line =~ /^\s{0,3}(`{3,}|~{3,})/) {
      $fence = $1;
      next;
    }
    push @prose, $line;
  }
  my $h1s = grep { /^# / } @prose;
  print "$path: $h1s H1 headings (want 1)\n" unless $h1s == 1;
  backward_findings($path, @lines);
  return @lines;
}

sub paths_only {
  my @lines = @_;
  my $end = front_end(@lines);
  return 0 unless defined $end && $end > 1 && $lines[1] =~ /\Apaths:/;
  return !grep { !/\A\s+-\s+\S/ } @lines[2 .. $end - 1];
}

my %dirs = map { m{\A(.*)/} ? ($1 => 1) : () } @ARGV;
my $launch = 0;
for my $path (@ARGV) {
  my $text = read_text($path);
  my @lines = check_markdown($path, $text, $ENV{RULE_LINES}, $ENV{RULE_CHARS}, 1);
  print "$path: nested in a folder inside .claude/rules; move it up into .claude/rules\n"
    if $path =~ m{(?:\A|/)\.claude/rules/[^/]+/};
  if (index($path, '.claude/rules/') == 0 && !paths_only(@lines)) {
    (my $body = $text) =~ s/$stamp_line/\n/;
    $launch += length decode('UTF-8', $body);
  }
  my $n = 0;
  for my $line (@lines) {
    $n++;
    my $len = length decode('UTF-8', $line);
    print "$path:$n: $len characters (cap $ENV{RULE_LINE_CHARS})\n" if $len > $ENV{RULE_LINE_CHARS};
  }
  print "$path: frontmatter other than a paths: list, the only frontmatter a rule takes\n"
    if @lines && $lines[0] eq '---' && !paths_only(@lines);
  print "$path: narrative heading; an H2 is a constraint, a scope or ## The Rule\n" if grep { /$narrative/ } @lines;
  my ($last) = reverse grep { !/^[[:space:]]*$/ } @lines;
  my ($stamp) = defined $last
    ? $last =~ /^[[:space:]]*<!-- audited: ([0-9a-f]{12}) -->[[:space:]]*$/ : ();
  if (!defined $stamp) {
    print "$path: no audit stamp; bin/commit reviews and stamps a rule once its text changes\n";
  } else {
    (my $body = $text) =~ s/$stamp_line/\n/;
    $body =~ s/\s*\z/\n/;
    print "$path: audit stamp does not match its body; bin/commit reviews and stamps a rule once its text changes\n"
      if $stamp ne substr(sha256_hex($body), 0, 12);
  }
  my $dir = $path =~ m{\A(.*)/} ? $1 : '.';
  my $home = $path =~ m{\A(.*/)\.claude/rules/} ? $1 : '';
  for my $line (@lines) {
    while ($line =~ /`([A-Za-z0-9\/._-]+\.md)`/g) {
      my $ref = $1;
      my @files = ($ref, "$home$ref");
      push @files, "$dir/$ref", ".claude/rules/$ref", map { "$_/$ref" } sort keys %dirs if index($ref, '/') < 0;
      print "$path: cites missing $ref\n"
        unless (grep { -f } @files) || $ref eq 'CLAUDE.md' || $ref eq 'README.md';
    }
  }
}

print ".claude/rules: $launch characters in rules loaded at launch (cap $ENV{LAUNCH_CHARS}); cut a rule or scope it with paths:\n"
  if $launch > $ENV{LAUNCH_CHARS};

if (-f 'CLAUDE.md') {
  my $text = read_text('CLAUDE.md');
  check_markdown('CLAUDE.md', $text, $ENV{CLAUDE_LINES}, $ENV{CLAUDE_CHARS}, 0);
  print "CLAUDE.md: points at the rules directory\n" if index($text, '.claude/rules') >= 0;
  for my $path (@ARGV) {
    (my $name = $path) =~ s{.*/}{};
    print "CLAUDE.md: names the rule $name\n" if $text =~ m{(?:(?<![\w./-])|\.claude/rules/)\Q$name\E(?![\w-])};
  }
}
