#!/usr/bin/env bash

RUST_QUIET_LINTS='\b(?:al[l]ow|expec[t])\s*\(|\brustfm[t](?:_skip)?\b'
RUST_HIDDEN_CODE='\A\s*ignor[e]\b|\bcfg_att[r]\s*\([\s\S]*,\s*ignor[e]\b|\A\s*coverag[e]\s*\(|\bcfg(?:_att[r])?\s*\([\s\S]*\bcoverag[e]\w*|\A\s*cfg\s*\([\s\S]*\b(?:clipp[y]\b|not\s*\((?:[^()]|\([^()]*\)|\b(?:any|all)\s*\()*\btes[t]\b)'

rust_quiet_attrs() {
  local path authored=() marked=()
  for path in "$@"; do
    if is_exempt "$path"; then marked+=("$path"); else authored+=("$path"); fi
  done
  [ "${#authored[@]}" -eq 0 ] ||
    ATTRS="$RUST_QUIET_LINTS|$RUST_HIDDEN_CODE" perl "$LIB/rust-quiet-attrs.pl" "${authored[@]}" || return 1
  [ "${#marked[@]}" -eq 0 ] || ATTRS="$RUST_HIDDEN_CODE" perl "$LIB/rust-quiet-attrs.pl" "${marked[@]}"
}
