#!/usr/bin/env bash

markdown_in() {
  git ls-files -z --cached --others --exclude-standard -- ":(literal)$1" | tr '\0' '\n' | grep '\.md$' || true
}
