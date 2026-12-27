#!/usr/bin/env bash

ancestor_names() {
  echo .python-version pyproject.toml ruff.toml .ruff.toml uv.toml pytest.ini .pytest.ini pytest.toml .pytest.toml \
    tox.ini setup.cfg mypy.ini .mypy.ini conftest.py
}

uv_lock_of() {
  local top dir
  top="$(git rev-parse --show-toplevel)"
  dir="$(cd "$(packages_home uv "$PWD")" && pwd -P)"
  while [ -n "$dir" ]; do
    if [ -f "$dir/uv.lock" ]; then
      printf '%s\n' "$dir/uv.lock"
      return 0
    fi
    [ "$dir" != "$top" ] || return 0
    dir="${dir%/*}"
  done
}

outside_seeds() {
  local lock python
  lock="$(uv_lock_of)"
  [ -n "$lock" ] || return 0
  python="$(uv python find '>=3.11' 2>/dev/null || command -v python3)" || {
    printf 'unresolved\tpython3\n'
    return 0
  }
  "$python" -I - "$lock" "$(pwd -P)" <<'PY' 2>/dev/null || printf 'unresolved\tuv.lock\n'
import os
import sys
import tomllib

lock, app = sys.argv[1], os.path.realpath(sys.argv[2])
base = os.path.dirname(lock)
with open(lock, "rb") as handle:
    packages = tomllib.load(handle).get("package", [])


def where(package):
    source = package.get("source", {})
    for key in ("editable", "path", "directory", "virtual"):
        if key in source:
            return os.path.realpath(os.path.join(base, source[key]))
    return None


named = {}
for package in packages:
    named.setdefault(package.get("name"), []).append(package)
queue = [package for package in packages if where(package) == app]
seen = set()
while queue:
    package = queue.pop()
    if id(package) in seen:
        continue
    seen.add(id(package))
    found = where(package)
    if found and found != app:
        print(f"path\t{found}")
    wanted = list(package.get("dependencies", []))
    for group in ("optional-dependencies", "dev-dependencies"):
        for items in package.get(group, {}).values():
            wanted.extend(items)
    for item in wanted:
        queue.extend(named.get(item.get("name"), []))
print(f"path\t{lock}")
print(f"path\t{os.path.join(base, 'pyproject.toml')}")
PY
}
