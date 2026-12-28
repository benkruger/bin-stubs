#!/usr/bin/env bash

orphan_sources() {
  local dir rc=0 listing kind path
  dir="$(tmp_dir bin-rust-modules)"
  cargo fmt -- --check --verbose --color never >"$dir/out" 2>"$dir/err" || rc=$?
  if grep -q '^error' "$dir/err" || { [ "$rc" -ne 0 ] && ! grep -q '^Diff in ' "$dir/out"; }; then
    cat "$dir/err" >&2
    echo "bin/build: cargo fmt could not read the module tree" >&2
    return 1
  fi
  listing="$(git ls-files -z --cached --others --exclude-standard -- '*.rs' | perl -MCwd=abs_path -e '
    use strict;
    use warnings;
    my %reached;
    open my $fh, "<", $ARGV[0] or die "bin/build: cannot read the cargo fmt listing\n";
    while (my $line = <$fh>) {
      chomp $line;
      next unless $line =~ /\AFormatting (.+)\z/;
      $reached{ abs_path($1) } = 1;
    }
    my @reached = keys %reached;
    my (%crates, %told);
    sub crate_of {
      my $dir = $_[0] =~ m{\A(.*)/} ? $1 : "";
      while ($dir ne "") {
        return $dir if -f "$dir/Cargo.toml";
        $dir = $dir =~ m{\A(.*)/} ? $1 : "";
      }
      return "";
    }
    local $/ = "\0";
    while (my $path = <STDIN>) {
      chomp $path;
      next if !-f $path || $reached{ abs_path($path) };
      my $crate = crate_of($path);
      if ($crate ne "") {
        next if -f "$crate/.cargo-checksum.json";
        unless (exists $crates{$crate}) {
          my $root = abs_path($crate);
          $crates{$crate} = grep { index($_, "$root/") == 0 } @reached;
        }
        unless ($crates{$crate}) {
          print "crate\t$crate\n" unless $told{$crate}++;
          next;
        }
      }
      print "file\t$path\n";
    }' "$dir/out")" || return
  [ -n "$listing" ] || return 0
  while IFS=$'\t' read -r kind path; do
    ! in_sibling_app "$path/" || continue
    printf '%s\t%s\n' "$kind" "$path"
  done <<<"$listing"
}
