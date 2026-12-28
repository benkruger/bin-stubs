#!/usr/bin/env bash

load seeds

formatted_edit() {
  local file
  file="$1/$(source_of "$2")"
  if [ "$2" = "rails" ]; then
    if grep -q "left + right" "$file"; then
      sed 's/left + right/right + left/g' "$file" >"$file.raw"
    else
      sed 's/right + left/left + right/g' "$file" >"$file.raw"
    fi
  elif grep -q "a + b" "$file"; then
    sed 's/a + b/b + a/g' "$file" >"$file.raw"
  else
    sed 's/b + a/a + b/g' "$file" >"$file.raw"
  fi
  cat "$file.raw" >"$file"
  rm "$file.raw"
}
