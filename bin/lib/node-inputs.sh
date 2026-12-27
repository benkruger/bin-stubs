#!/usr/bin/env bash

# shellcheck source=imports.sh
. "${BASH_SOURCE[0]%/*}/imports.sh"

extends_chain() {
  local path label
  while IFS=$'\t' read -r label path; do
    printf 'extends %s %s\n' "$label" "$(git hash-object --no-filters -- "$path")" || return 1
  done < <(perl -MJSON::PP -MCwd=abs_path -e '
    require(shift() . "/path_label.pl");
    my $app = abs_path(".");
    my $top = abs_path(shift) // $app;
    my @queue = @ARGV;
    my %start = map { $_ => 1 } @ARGV;
    my %seen;
    sub resolve {
      my ($dir, $spec) = @_;
      my @tries = $spec =~ m{\A(?:\.\.?/|/)} ? ($spec =~ m{\A/} ? $spec : "$dir/$spec") : ();
      unless (@tries) {
        for (my $up = $dir; ; $up = "$up/..") {
          push @tries, "$up/node_modules/$spec";
          last if abs_path($up) eq "/";
        }
        push @tries, "$dir/$spec";
      }
      for my $try (@tries) {
        for my $file ($try, "$try.json", "$try/tsconfig.json") {
          return $file if -f $file && !foreign($file, $top);
        }
      }
      return;
    }
    while (defined(my $file = shift @queue)) {
      my $real = abs_path($file) // next;
      next if $seen{$real}++;
      open my $fh, "<", $file or next;
      my $text = do { local $/; <$fh> };
      close $fh;
      print path_label($file, $app, $top), "\t$file\n" unless $start{$file};
      $text =~ s/\A\xEF\xBB\xBF//;
      (my $clean = $text) =~ s{("(?:[^"\\]|\\.)*")|//[^\n]*|/\*.*?\*/}{defined $1 ? $1 : ""}gse;
      $clean =~ s/,(\s*[}\]])/$1/g;
      my $data = eval { JSON::PP->new->decode($clean) };
      next unless ref $data eq "HASH" && defined $data->{extends};
      my $dir = $file =~ m{\A(.*)/} ? $1 : ".";
      for my $parent (ref $data->{extends} eq "ARRAY" ? @{ $data->{extends} } : ($data->{extends})) {
        my $next = resolve($dir, $parent);
        push @queue, $next if defined $next;
      }
    }' "$GATE_LIB" "$(git rev-parse --show-toplevel)" "$@")
}

import_seeds() {
  local path above=()
  while IFS= read -r path; do
    above+=("$path")
  done < <(configs_above "${ANCESTOR_NAMES[@]}")
  imported_files "${LEFT_OUT[@]+"${LEFT_OUT[@]}"}" -- "${above[@]+"${above[@]}"}" 2>/dev/null ||
    printf 'unresolved\timports\n'
}

outside_reads() {
  printf '%s\n' "$GATE_LIB/node_inputs.pl"
}
