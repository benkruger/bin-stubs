use strict;
use warnings;

sub close_paren {
  my ($code, $at) = @_;
  my $depth = 0;
  while ($at < length $code) {
    my $c = substr $code, $at, 1;
    if ($c eq '"') {
      $at = index $code, '"', $at + 1;
    } elsif ($c eq '(') {
      $depth++;
    } elsif ($c eq ')' && --$depth == 0) {
      return $at;
    }
    $at++;
  }
  die "a parenthesis that does not close\n";
}

sub awk_strings {
  my ($code) = @_;
  my $last = "\n";
  my $blank = '';
  while ((pos($code) // 0) < length $code) {
    if ($code =~ /\G"(?:[^"\\]|\\.)*"/gcs || ($last !~ /[\w\$)\]"]/ && $code =~ m{\G/(?:[^/\\]|\\.)*/}gcs)) {
      $blank .= '"' . '_' x (length($&) - 2) . '"';
      $last = '"';
    } else {
      $code =~ /\G(.)/gcs;
      $blank .= $1;
      $last = $1 if $1 !~ /[ \t]/;
    }
  }
  return $blank;
}

sub mark_awk {
  my ($code, $hit) = @_;
  my $blank = awk_strings($code);
  my @edits;
  my %kind;
  while ($blank =~ /\b(if|while|for)\s*(?=\()/g) {
    my ($word, $open) = ($1, pos $blank);
    my $close = close_paren($blank, $open);
    my $after = substr($blank, $close + 1) =~ /\A(\s*)(\{|;|\z)?/ ? $2 // 'bare' : 'bare';
    my $kind = $word eq 'if' ? 'branch' : 'loop';
    if ($after eq '{') {
      $kind{ $close + 1 + length $1 } = $kind;
    } elsif ($after eq 'bare') {
      my ($from, $to) = ($open + 1, $close);
      if ($word eq 'for') {
        substr($blank, $from, $to - $from) =~ /\A([^;]*;)([^;]*);/ or die "a loop over an array that needs braces\n";
        ($from, $to) = ($from + length $1, $from + length($1) + length $2);
      }
      push @edits, [$from, sub { '(' }], [$to, sub { ') && ' . $hit->($open, $kind) }];
    }
  }
  while ($blank =~ /\belse\b(?!\s*(?:if\b|\{))/g) {
    my $at = pos $blank;
    push @edits, [$at, sub { ' if (' . $hit->($at, 'branch') . ')' }];
  }
  $kind{ pos($blank) - 1 } = 'branch' while $blank =~ /\belse\s*\{/g;
  $kind{ pos($blank) - 1 } = 'function' while $blank =~ /\bfunction\s+\w+\s*\([^)]*\)\s*\{/g;
  while ($blank =~ /\{/g) {
    my $at = pos $blank;
    push @edits, [$at, sub { $hit->($at, $kind{ $at - 1 } // 'action') . ';' }];
  }
  return @edits;
}

sub jq_code {
  my ($code, $at, $mark, $semicolon) = @_;
  my $first;
  pos($$code) = $at;
  while (pos($$code) < length $$code) {
    if ($$code =~ /\G"/gc) {
      until ($$code =~ /\G"/gc) {
        if ($$code =~ /\G\\\(/gc) {
          jq_code($code, pos $$code, $mark);
        } else {
          $$code =~ /\G(?:\\.|[^"\\])/gcs or die "a string that does not end\n";
        }
      }
    } elsif ($$code =~ /\G(?:\.\s*|\$|\@)[A-Za-z_]\w*/gc || $$code =~ /\G[A-Za-z_]\w*\s*:(?!:)/gc) {
      next;
    } elsif ($$code =~ /\Gdef\s+\w+\s*(?:\([^)]*\))?\s*:/gc) {
      $mark->(pos $$code, 'function');
    } elsif ($$code =~ /\Gelse\s+(?:\.|empty)\s+end\b/gc) {
      next;
    } elsif ($$code =~ /\G(?:then|else)\b/gc) {
      $mark->(pos $$code, 'branch');
    } elsif ($$code =~ /\G(?:as\s+\$\w+|(?:map|map_values|with_entries|any|all)\b)\s*\(/gc) {
      my ($open, $second) = (pos $$code, $& =~ /\Aas/);
      my $next = jq_code($code, $open, $mark, 1);
      die "a reduce with no update\n" if $second && !defined $next;
      $mark->($next // $open, 'loop');
    } elsif ($$code =~ /\G\(/gc) {
      jq_code($code, pos $$code, $mark);
    } elsif ($$code =~ /\G\)/gc) {
      return $first;
    } elsif ($$code =~ /\G;/gc) {
      $first //= pos $$code;
    } else {
      $$code =~ /\G(?:\w+|.)/gcs;
    }
  }
  return;
}

sub mark_jq {
  my ($code, $hit) = @_;
  my @edits;
  jq_code(\$code, 0, sub {
    my ($at, $kind) = @_;
    push @edits, [$at, sub { $hit->($at, $kind) . '|' }];
  });
  return @edits;
}

sub mark_filter {
  my ($language, $code, $line, $spot) = @_;
  my $hit = sub {
    my ($at, $kind) = @_;
    return ' s_("' . $spot->($line + (substr($code, 0, $at) =~ tr/\n//), $kind) . '")';
  };
  my @edits = sort { $a->[0] <=> $b->[0] } $language eq 'awk' ? mark_awk($code, $hit) : mark_jq($code, $hit);
  return $code unless @edits;
  my ($marked, $from) = ('', 0);
  for my $edit (@edits) {
    $marked .= substr($code, $from, $edit->[0] - $from) . $edit->[1]->();
    $from = $edit->[0];
  }
  $marked .= substr $code, $from;
  return 'def s_(i): ("spot \(i)"|debug|empty),.;' . $marked if $language eq 'jq';
  return $marked . "\n" . 'function s_(i,f){f=ENVIRON["HITS"];if(f&&!s__[i]++){print i>>f;close(f)}return 1}';
}

1;
