#!/usr/bin/env bash

orphan_sources() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  git ls-files -z --cached --others --exclude-standard -- '*.rs' 'Cargo.toml' '*/Cargo.toml' | perl -0 -e '
    use strict;
    use warnings;
    sub slurp {
      open my $fh, "<", $_[0] or return "";
      local $/;
      my $text = <$fh>;
      return defined $text ? $text : "";
    }
    sub norm {
      my @out;
      for my $part (split m{/}, $_[0]) {
        next if $part eq "." || $part eq "";
        if ($part eq "..") {
          pop @out;
        } else {
          push @out, $part;
        }
      }
      return join "/", @out;
    }
    my $quoted = qr/(?:"([^"]+)"|\x27([^\x27]+)\x27)/;
    my @paths = map { s{\A\./}{}r } grep { length } split /\0/, do { local $/; <STDIN> };
    my %rs = map { $_ => 1 } grep { /\.rs\z/ && !m{(?:\A|/)target/} } @paths;
    my (%root, %modrs, @queue);
    for my $manifest (grep { m{(?:\A|/)Cargo\.toml\z} } @paths) {
      my $text = slurp($manifest);
      next unless $text =~ /^\s*\[package\]/m;
      my $dir = $manifest =~ m{\A(.*)/} ? "$1/" : "";
      my @roots = map { "$dir$_" } qw(src/lib.rs src/main.rs build.rs);
      push @roots, grep { m{\A\Q$dir\E(?:src/bin|tests|examples|benches)/(?:[^/]+\.rs|[^/]+/main\.rs)\z} } keys %rs;
      my $table = "";
      for my $line (split /\n/, $text) {
        if ($line =~ /^\s*\[\[?\s*([^\]]+?)\s*\]\]?/) {
          $table = $1;
          next;
        }
        if ($table =~ /\A(?:lib|bin|test|bench|example)\z/ && $line =~ /^\s*path\s*=\s*$quoted/) {
          push @roots, norm($dir . ($1 // $2));
        } elsif ($table eq "package" && $line =~ /^\s*build\s*=\s*$quoted/) {
          push @roots, norm($dir . ($1 // $2));
        }
      }
      for my $file (grep { $rs{$_} } @roots) {
        $root{$file} = 1;
        push @queue, $file;
      }
    }
    my %reached;
    while (defined(my $file = shift @queue)) {
      next if $reached{$file}++;
      (my $clean = slurp($file)) =~ s{("(?:[^"\\]|\\.)*")|//[^\n]*|/\*.*?\*/}{defined $1 ? $1 : ""}gse;
      (my $code = $clean) =~ s{"(?:[^"\\]|\\.)*"|\x27(?:[^\x27\\\n]|\\.)\x27}{" " x length($&)}gse;
      my $dir = $file =~ m{\A(.*)/} ? "$1/" : "";
      my ($stem) = $file =~ m{([^/]+)\.rs\z};
      my $base = $root{$file} || $modrs{$file} || $stem =~ /\A(?:lib|main|mod)\z/ ? $dir : "$dir$stem/";
      my @stack;
      while ($code =~ /((?:#\s*\[[^\]]*\]\s*)*)(?:pub(?:\s*\([^)]*\))?\s+)?\bmod\s+(?:r#)?(\w+)\s*([;{])|([{}])/g) {
        my ($name, $kind, $brace, $from, $to) = ($2, $3, $4, $-[1], $+[1]);
        if (defined $brace) {
          if ($brace eq "{") {
            push @stack, undef;
          } else {
            pop @stack;
          }
          next;
        }
        if ($kind eq "{") {
          push @stack, $name;
          next;
        }
        my $inline = join "", map { "$_/" } grep { defined } @stack;
        my $attrs = substr($clean, $from, $to - $from);
        if ($attrs =~ /#\s*\[\s*path\s*=\s*"([^"]+)"/) {
          my $path = norm("$dir$inline$1");
          $modrs{$path} = 1;
          push @queue, $path if $rs{$path};
        } else {
          push @queue, grep { $rs{$_} } norm("$base$inline$name.rs"), norm("$base$inline$name/mod.rs");
        }
      }
      while ($clean =~ /\binclude!\s*\(\s*"([^"]+)"/g) {
        my $path = norm("$dir$1");
        push @queue, $path if $rs{$path};
      }
    }
    print "$_\n" for sort grep { !$reached{$_} } keys %rs;'
}
