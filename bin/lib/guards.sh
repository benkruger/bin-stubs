#!/usr/bin/env bash

GUARDS="${BASH_SOURCE[0]%/*}/../../tests/guards"

guard_value() {
  sed -n "s/^$1=['(]\{0,1\}\(.*[^')]\)[')]\{0,1\}\$/\1/p" "$GUARDS"
}

rule_findings() {
  RULE_LINES="$(guard_value MAX_RULE_LINES)" RULE_CHARS="$(guard_value MAX_RULE_CHARS)" \
    RULE_LINE_CHARS="$(guard_value MAX_RULE_LINE_CHARS)" CLAUDE_LINES="$(guard_value MAX_CLAUDE_LINES)" \
    CLAUDE_CHARS="$(guard_value MAX_CLAUDE_CHARS)" LAUNCH_CHARS=-1 BACKWARD="$(guard_value BACKWARD_FACING)" \
    NARRATIVE="$(guard_value NARRATIVE_HEADING)" perl "${GUARDS%/*}/lib/markdown-findings.pl" "$@"
}

rule_body() {
  perl -0777 -pe 's/\n<!-- audited: [0-9a-f]{12} -->\s*\z/\n/; s/\s*\z/\n/' "$1"
}

rule_hash() { rule_body "$1" | shasum -a 256 | cut -c1-12; }
