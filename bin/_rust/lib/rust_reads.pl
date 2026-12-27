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
    } elsif ($text =~ m{\G/\*.*?\*/}gcs) {
      next;
    } elsif ($text =~ /\Gr(#*)"(.*?)"\1/gcs) {
      push @tokens, ['string', $2];
    } elsif ($text =~ /\G"((?:[^"\\]++|\\.)*+)"/gcs) {
      push @tokens, ['string', rust_unescape($1)];
    } elsif ($text =~ /\G'(?:[^'\\]|\\(?:u\{[^}]*\}|x..|.))'/gcs) {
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
    return unless $is->($at, 'name') && $is->($at + 1, 'mark', qr/\A!\z/) && $is->($at + 2, 'mark', $opened);
    my $macro = $tokens[$at][1];
    $at += 3;
    if ($macro eq 'env' && $is->($at, 'string')) {
      my $name = $tokens[$at][1];
      $at++ until !defined $tokens[$at] || $is->($at, 'mark', $closed);
      return $name eq 'CARGO_MANIFEST_DIR' ? ($folder, $at + 1) : ();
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
  my @paths;
  for my $at (0 .. $#tokens) {
    next unless $is->($at, 'name', qr/\Ainclude(?:_str|_bytes)?\z/) && $is->($at + 1, 'mark', qr/\A!\z/) && $is->($at + 2, 'mark', $opened);
    my ($path) = $value->($at + 3);
    push @paths, $path if defined $path;
  }
  return @paths;
}

1;
