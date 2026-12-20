#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"
# shellcheck source=../../lib/tmp.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/tmp.sh"

orphan_sources() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  local dir rc=0 listing path top apps=()
  dir="$(tmp_dir bin-rust-modules)"
  cargo fmt -- --check --verbose --color never >"$dir/out" 2>"$dir/err" || rc=$?
  if grep -q '^error' "$dir/err" || { [ "$rc" -ne 0 ] && ! grep -q '^Diff in ' "$dir/out"; }; then
    cat "$dir/err" >&2
    echo "bin/build: cargo fmt could not read the module tree" >&2
    return 1
  fi
  rc=0
  listing="$(git ls-files -z --cached --others --exclude-standard -- '*.rs' | perl -MCwd=abs_path -e '
    use strict;
    use warnings;
    my %reached;
    open my $fh, "<", $ARGV[0] or die "bin/build: cannot read the cargo fmt listing\n";
    while (my $line = <$fh>) {
      chomp $line;
      next unless $line =~ /\AFormatting (.+)\z/;
      my $real = abs_path($1);
      $reached{$real} = 1 if defined $real;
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
      $path =~ s{\A\./}{};
      next if $path =~ m{(?:\A|/)target/} || !-f $path;
      my $real = abs_path($path);
      next if defined $real && $reached{$real};
      my $crate = crate_of($path);
      if ($crate ne "") {
        next if -f "$crate/.cargo-checksum.json";
        unless (exists $crates{$crate}) {
          my $root = abs_path($crate) // "";
          $crates{$crate} = grep { index($_, "$root/") == 0 } @reached;
        }
        unless ($crates{$crate}) {
          print "crate\t$crate\n" unless $told{$crate}++;
          next;
        }
      }
      print "file\t$path\n";
    }' "$dir/out")" || rc=$?
  [ "$rc" -eq 0 ] || return "$rc"
  [ -n "$listing" ] || return 0
  if [ "$(pwd -P)" = "$(git rev-parse --show-toplevel)" ]; then
    while IFS= read -r top; do
      if is_app_dir "$PWD/$top"; then
        apps+=("$top")
      fi
    done < <(printf '%s\n' "$listing" | cut -f2 | awk -F/ '{ print $1 }' | sort -u)
  fi
  while IFS=$'\t' read -r kind path; do
    for top in ${apps[@]+"${apps[@]}"}; do
      [[ "$path" != "$top" && "$path" != "$top"/* ]] || continue 2
    done
    printf '%s\t%s\n' "$kind" "$path"
  done <<<"$listing"
}
