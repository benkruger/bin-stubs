use strict;
use warnings;

my %rust_escape = (n => "\n", r => "\r", t => "\t", 0 => "\0", '\\' => '\\', '"' => '"', q(') => q('));

sub rust_unescape {
  my ($text) = @_;
  $text =~ s{\\(?:\r?\n\s*()|x([0-9A-Fa-f]{2})|u\{([0-9A-Fa-f_]+)\}|(.))}{
    defined $1 ? '' : defined $2 ? chr hex $2 : defined $3 ? chr hex($3 =~ tr/_//dr) : $rust_escape{$4} // $4
  }gsex;
  return $text;
}

sub rust_tokens {
  my ($text) = @_;
  my @tokens;
  while (1) {
    if ($text =~ m{\G(?:\s+|//[^\n]*)}gc) {
      next;
    } elsif ($text =~ m{\G(/\*(?:[^/*]++|/(?!\*)|\*(?!/)|(?1))*+\*/)}gc) {
      next;
    } elsif ($text =~ /\G[bc]?r(#*)"(.*?)"\1/gcs) {
      push @tokens, ['string', $2];
    } elsif ($text =~ /\G[bc]?"((?:[^"\\]++|\\.)*+)"/gcs) {
      push @tokens, ['string', rust_unescape($1)];
    } elsif ($text =~ /\Gb?'(?:[^'\\]|\\(?:u\{[^}]*\}|x..|.))'/gcs) {
      push @tokens, ['char', ''];
    } elsif ($text =~ /\G'?(?:r#)?([A-Za-z_\x80-\xff][\w\x80-\xff]*)/gc) {
      push @tokens, ['name', $1];
    } elsif ($text =~ /\G(.)/gcs) {
      push @tokens, ['mark', $1];
    } else {
      return @tokens;
    }
  }
}

sub rust_reads {
  my ($text, $folder) = @_;
  my @tokens = rust_tokens($text);
  my $is = sub {
    my ($at, $kind, $value) = @_;
    my $token = $tokens[$at] or return 0;
    return $token->[0] eq $kind && (!defined $value || $token->[1] =~ $value);
  };
  my ($opened, $closed) = (qr/\A[(\[{]\z/, qr/\A[)\]}]\z/);
  my $value;
  $value = sub {
    my ($at) = @_;
    return ($tokens[$at][1], $at + 1) if $is->($at, 'string');
    return ("\1", $at + 2) if $is->($at, 'mark', qr/\A\$\z/) && $is->($at + 1, 'name');
    return unless $is->($at, 'name') && $is->($at + 1, 'mark', qr/\A!\z/) && $is->($at + 2, 'mark', $opened);
    my $macro = $tokens[$at][1];
    $at += 3;
    if ($macro eq 'env' && $is->($at, 'string')) {
      my $name = $tokens[$at][1];
      $at++ until !defined $tokens[$at] || $is->($at, 'mark', $closed);
      return $name eq 'CARGO_MANIFEST_DIR' ? ($folder, $at + 1) : $name eq 'OUT_DIR' ? ("\0", $at + 1)
        : $name =~ /\ACARGO_(?:PKG_(?:NAME|VERSION\w*)|CRATE_NAME|BIN_NAME)\z/ ? ("\2", $at + 1) : ();
    }
    if ($macro eq 'stringify') {
      for (my $depth = 1; $depth > 0; $at++) {
        return unless defined $tokens[$at];
        $depth += $is->($at, 'mark', $opened) - $is->($at, 'mark', $closed);
      }
      return ("\2", $at);
    }
    return unless $macro eq 'concat';
    my $joined = '';
    until ($is->($at, 'mark', $closed)) {
      (my $part, $at) = $value->($at) or return;
      $joined .= $part;
      $at++ if $is->($at, 'mark', qr/\A,\z/);
    }
    return ($joined, $at + 1);
  };
  my (@paths, @templates, $unknown);
  my $attribute = '';
  for my $at (0 .. $#tokens) {
    if ($is->($at, 'mark', qr/\A#\z/) && $is->($at + 1, 'mark', qr/\A\[\z/) && $is->($at + 2, 'name')) {
      $attribute = $tokens[$at + 2][1];
    } elsif ($is->($at, 'mark', qr/\A[;{}]\z/)) {
      $attribute = '';
    } elsif ($attribute =~ /\A(?:path|cfg_attr)\z/ && $is->($at, 'name', qr/\Apath\z/) && $is->($at + 1, 'mark', qr/\A=\z/) && $is->($at + 2, 'string')) {
      push @paths, $tokens[$at + 2][1];
    } elsif ($is->($at, 'name', qr/\Ainclude(?:_str|_bytes)?\z/) && $is->($at + 1, 'mark', qr/\A!\z/) && $is->($at + 2, 'mark', $opened)) {
      my ($path) = $value->($at + 3);
      if (!defined $path) {
        $unknown = 1;
      } elsif ($path =~ /[\1\2]/) {
        push @templates, $path;
      } elsif (index($path, "\0") < 0) {
        push @paths, $path;
      }
    }
  }
  return ($unknown, \@templates, @paths);
}

sub rust_filled {
  my ($template, @strings) = @_;
  return grep { !m{/\z} } map { $template =~ s/\x01/$_/r } @strings if $template =~ /\A[^\1\2]*\x01[^\1\2]*\z/;
  my @starts = $template =~ /\A\x01/ ? map({ $template =~ s/\x01/$_/r } grep { m{\A/|\A\.\.(?:/|\z)} } @strings) : $template;
  return map { m{\A([^\1\2]*/)} ? $1 : () } @starts;
}

sub rust_strings {
  my ($text) = @_;
  return map { $_->[1] } grep { $_->[0] eq 'string' && length $_->[1] && $_->[1] !~ /[\0\n]/ } rust_tokens($text);
}

1;
