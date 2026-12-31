#!/usr/bin/env bash

load seeds

formatted_edit() {
  perl -pi -e 's/(\w+) \+ (\w+)/$2 + $1/' "$1/$(source_of "$2")"
}
