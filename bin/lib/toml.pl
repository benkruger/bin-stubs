use strict;
use warnings;

my %escape = (b => "\b", t => "\t", n => "\n", f => "\f", r => "\r", e => "\e", '"' => '"', '\\' => '\\');
my $gap = qr/(?:[ \t\r\n]|#[^\n]*+)*+/;

sub toml_basic {
  my ($text, $many) = @_;
  $text =~ s/\A\r?\n// if $many;
  $text =~ s{\\(?:([ \t]*\r?\n)[ \t\r\n]*|x([0-9A-Fa-f]{2})|u([0-9A-Fa-f]{4})|U([0-9A-Fa-f]{8})|(.))}{
    defined $1 ? '' : defined $5 ? $escape{$5} // die "bad escape \\$5\n" : chr hex($2 // $3 // $4)
  }gsex;
  return $text;
}

sub toml_entries {
  my ($text) = @_;
  my (@found, @table);
  my $line = sub { (substr($text, 0, $_[0]) =~ tr/\n//) + 1 };
  my $stop = sub { die 'line ', $line->(pos($text) // 0), ": $_[0]\n" };
  my $key = sub {
    my @parts;
    while (1) {
      $text =~ /\G[ \t]*/gc;
      if ($text =~ /\G([A-Za-z0-9_-]+)/gc) {
        push @parts, $1;
      } elsif ($text =~ /\G"((?:[^"\\\n]|\\.)*)"/gc) {
        push @parts, toml_basic($1);
      } elsif ($text =~ /\G'([^'\n]*)'/gc) {
        push @parts, $1;
      } else {
        $stop->('no key');
      }
      return @parts unless $text =~ /\G[ \t]*\./gc;
    }
  };
  my $value;
  $value = sub {
    my @path = @_;
    my $at = $line->(pos $text);
    my $add = sub { push @found, { path => [@path], line => $at, type => $_[0], value => $_[1] } };
    $at++ if $text =~ /\G(?:"""|\x27\x27\x27)\r?\n/;
    if ($text =~ /\G"""((?:[^\\]|\\.)*?"{0,2})"""(?!")/gcs) {
      $add->('string', toml_basic($1, 1));
    } elsif ($text =~ /\G'''(.*?'{0,2})'''(?!')/gcs) {
      $add->('string', $1 =~ s/\A\r?\n//r);
    } elsif ($text =~ /\G"((?:[^"\\\n]|\\.)*)"/gc) {
      $add->('string', toml_basic($1));
    } elsif ($text =~ /\G'([^'\n]*)'/gc) {
      $add->('string', $1);
    } elsif ($text =~ /\G\[/gc) {
      $add->('array', '');
      until ($text =~ /\G$gap\]/gc) {
        $text =~ /\G$gap/gc;
        $value->(@path, '[]');
        next if $text =~ /\G$gap,/gc;
        $text =~ /\G$gap\]/gc or $stop->('an array that does not end');
        last;
      }
    } elsif ($text =~ /\G\{/gc) {
      $add->('table', '');
      until ($text =~ /\G$gap\}/gc) {
        $text =~ /\G$gap/gc;
        my @inner = $key->();
        $text =~ /\G[ \t]*=[ \t]*/gc or $stop->('no value');
        $value->(@path, @inner);
        next if $text =~ /\G$gap,/gc;
        $text =~ /\G$gap\}/gc or $stop->('an inline table that does not end');
        last;
      }
    } elsif ($text =~ /\G(true|false)(?![\w-])/gc) {
      $add->('bool', $1);
    } elsif ($text =~ /\G([0-9]{4}-[0-9]{2}-[0-9]{2}(?:[Tt ][0-9]{2}:[0-9:.]+(?:[Zz]|[+-][0-9]{2}:[0-9]{2})?)?|[0-9]{2}:[0-9:.]+)/gc) {
      $add->('date', $1);
    } elsif ($text =~ /\G([+-]?(?:0x[0-9A-Fa-f_]+|0o[0-7_]+|0b[01_]+|[0-9][0-9_]*))(?![\w.+-])/gc) {
      $add->('integer', $1 =~ tr/_//dr);
    } elsif ($text =~ /\G([+-]?(?:inf|nan|[0-9][0-9_]*(?:\.[0-9_]+)?(?:[eE][+-]?[0-9_]+)?))(?![\w.+-])/gc) {
      $add->('float', $1 =~ tr/_//dr);
    } else {
      $stop->('no value');
    }
  };
  pos($text) = 0;
  $text =~ /\G\x{FEFF}/gc;
  while ($text =~ /\G$gap/gc && pos($text) < length $text) {
    if ($text =~ /\G\[(\[?)/gc) {
      my ($at, $many) = ($line->(pos $text), $1);
      @table = $key->();
      $text =~ ($many ? qr/\G[ \t]*\]\]/ : qr/\G[ \t]*\]/) or $stop->('a table header that does not end');
      $many ? $text =~ /\G[ \t]*\]\]/gc : $text =~ /\G[ \t]*\]/gc;
      push @found, { path => [@table], line => $at, type => 'table', value => '' };
    } else {
      my @name = $key->();
      $text =~ /\G[ \t]*=[ \t]*/gc or $stop->('no value');
      $value->(@table, @name);
    }
    $text =~ /\G[ \t]*(?:#[^\n]*)?\r?(?:\n|\z)/gc or $stop->('more than one value on a line');
  }
  return @found;
}

sub toml_file {
  my ($path) = @_;
  open my $fh, '<:encoding(UTF-8)', $path or die "$path: $!\n";
  my $text = do { local $/; <$fh> };
  return toml_entries($text // '');
}

1;
