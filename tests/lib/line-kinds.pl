use strict;
use warnings;
use FindBin;
require "$FindBin::Bin/slash-lex.pl";

my $tag_rest = qr/(?:"[^"]*"|'[^']*'|[^>"'])*+/;
my $raw_tags = qr/script|style|textarea|title/i;
my $marker = qr/(?:[\w-]+:)*inject:[\w:-]+|endinject|bower:\w+|endbower|build:\w+(?:\s+\S+)*|endbuild|jhipster-needle-[\w-]+(?:\s.*)?|(?:ssr-outlet|preload-links|app-html|app-head)/s;
my $upper_name = qr/(?-i:[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)/;
my $placeholder = qr/(?!(?:todo|fixme|xxx|hack|wip):?\z)[\w:.-]+/i;
my $read_markup = qr/\A(?:\[if\b|<!\[endif\]|$placeholder\z|\s+(?:$marker|$upper_name)\s*\z|\s*\/?ko\b)/i;

sub sheet_lines {
  my ($text) = @_;
  my @found;
  while ($text =~ /\G(?:"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|\burl\(\s*(?!["'\s])[^)]*\)|(\/\*.*?(?:\*\/|\z)|\/\/[^\n]*)|.)/gsi) {
    push @found, line_at($text, $-[1]) if defined $1;
  }
  return @found;
}

sub html_lines {
  my ($text) = @_;
  my @found;
  while ($text =~ /\G.*?(?:<!--(.*?)(?:-->|\z)|<($raw_tags)(?=[\s\/>])($tag_rest)>(.*?)(?:<\/\g2\s*>|\z)|<[A-Za-z\/]$tag_rest>|\z)/gsi) {
    my ($comment, $tag, $attributes, $body) = ($1, $2, $3, $4);
    if (defined $comment) {
      push @found, line_at($text, $-[1]) unless $comment =~ $read_markup;
    } elsif (defined $tag) {
      my $before = line_at($text, $-[4]) - 1;
      my ($type) = $attributes =~ /\btype\s*=\s*["']?([^"'\s>]*)/i;
      if (lc $tag eq 'style') {
        push @found, map { $_ + $before } slash_lines($body, 1, 'style.css');
      } elsif (lc $tag eq 'script' && (!defined $type || $type =~ /\A(?:|module|(?:text|application)\/javascript)\z/i)) {
        push @found, map { $_ + $before } slash_lines($body, 0, 'script.ts');
      }
    }
    last if pos($text) >= length $text;
  }
  return @found;
}

sub docker_lines {
  my @lines = split /\n/, $_[0], -1;
  my (@found, @closers);
  my $head = 1;
  for my $k (0 .. $#lines) {
    my $line = $lines[$k] =~ s/\r\z//r;
    if (@closers) {
      shift @closers if $line eq $closers[0];
      next;
    }
    $head &&= $line =~ /\A\s*#\s*(?:syntax|escape|check)\s*=/i;
    next if $head;
    if ($line =~ /\A\s*#/) {
      push @found, $k + 1;
      next;
    }
    while ($line =~ /(?:\A|\s)\d*<<(?:(["'])(.+?)\1|([^\s"'<>|&;()\\]+))/g) {
      my $name = $2 // $3;
      push @closers, $name if grep { $_ eq $name } @lines[$k + 1 .. $#lines];
    }
  }
  return @found;
}

sub make_comment {
  my ($text) = @_;
  my ($rule, $set) = (0, 0);
  while ($text =~ /\G(?:\\.|\$\$|\$(\((?:[^()]++|(?1))*+\)|(\{(?:[^{}]++|(?2))*+\}))|(\$[({])|([#;:=])|.)/gs) {
    my ($open, $mark) = ($3, $4 // '');
    return if defined $open || ($mark eq ';' && $rule);
    return $+[0] - 1 if $mark eq '#';
    $rule = 1 if $mark eq ':' && !$set && $text !~ /\G:*=/gc;
    $set = 1 if $mark eq '=';
  }
  return;
}

sub make_lines {
  my @lines = split /\n/, $_[0], -1;
  my @found;
  my $next = 0;
  while ($next < @lines) {
    my $k = $next++;
    my $line = $lines[$k];
    $line .= "\n" . $lines[$next++] while $line =~ /(?<!\\)(?:\\\\)*\\\z/ && $next < @lines;
    if ($line =~ /\A\s*@?#/) {
      push @found, $k + 1;
    } elsif ($line !~ /\A\t/) {
      my $at = make_comment($line) // next;
      push @found, $k + 1 + (substr($line, 0, $at) =~ tr/\n//);
    }
  }
  return @found;
}

sub env_lines {
  my @lines = split /\n/, $_[0], -1;
  my @found;
  for my $k (0 .. $#lines) {
    my $line = $lines[$k];
    if ($line =~ /\A\s*#/) {
      push @found, $k + 1;
    } elsif ($line =~ /\A\s*[\w.-]+\s*=\s*(["'`])(.*)\z/s) {
      my ($open, $rest) = ($1, $2);
      push @found, $k + 1 if $rest =~ /\A(?:[^\\$open]|\\.)*$open\s+#/s;
    } elsif ($line =~ /\A\s*[\w.-]+\s*=\s*[^\s#"'`][^"'`]*?\s#/) {
      push @found, $k + 1;
    }
  }
  return @found;
}

sub marked_lines {
  my ($text, $mark) = @_;
  my @lines = split /\n/, $text, -1;
  return map { $_ + 1 } grep { $lines[$_] =~ $mark } 0 .. $#lines;
}

my @kinds = (
  [qr/\.html?\z/, \&html_lines],
  [qr/\.(?:scss|less)\z/, \&sheet_lines],
  [qr/(?:\A|\/)(?:Dockerfile|Containerfile)(?:\.[^\/]+)?\z|\.dockerfile\z/i, \&docker_lines],
  [qr/(?:\A|\/)(?:GNUm|[Mm])akefile\z|\.mk\z/, \&make_lines],
  [qr/(?:\A|\/)\.env(?:\.[^\/]+)?\z|\.env\z/, \&env_lines],
  [qr/\.ini\z|(?:\A|\/)(?:setup\.cfg|\.editorconfig)\z/, sub { marked_lines($_[0], qr/\A\s*[#;]/) }],
  [qr/\.xcconfig\z/, sub { marked_lines($_[0], qr/\A(?!\s*#include).*?\/\/|\A\s*#include\??\s*"[^"]*"\s*\/\//) }],
  [qr/(?:\A|\/)(?:\.gitignore|\.gitattributes|\.dockerignore|\.shellcheckrc)\z/, sub { marked_lines($_[0], qr/\A\s*#/) }],
);

sub lines_of_kind {
  my ($path) = @_;
  my ($kind) = grep { $path =~ $_->[0] } @kinds;
  return $kind && $kind->[1];
}

1;
