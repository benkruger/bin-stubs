#!/usr/bin/env bash

test_shell_reads() {
  say "a shell app's hash covers the scripts and files outside it that its own scripts run or read, and no other"
  local repo file name
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  mkdir -p "$repo/shared/parts" "$repo/tool/lib" "$repo/tool/test"
  for file in word argued tracked input chained assigned defaulted sourced parts/one.sh unread commented named written; do
    printf '#!/usr/bin/env bash\necho one\n' >"$repo/shared/$file"
  done
  printf '%s\n' '#!/usr/bin/env bash' "\"\$(dirname \"\$0\")/chained\"" >"$repo/shared/word"
  cat >"$repo/tool/greet" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# "$here/../shared/commented"
echo '"$here/../shared/commented"' "$HOME" "$unset/../shared/unread"
cd "$here/.."
mkdir -p "$here/../shared"
ls "$here/.." "$here"/../*
EOF
  for file in commented unread; do
    skips "$repo/tool" shell "$repo/shared/$file"
  done
  cat >"$repo/tool/greet" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"$here/../shared/word"
bash "$here/../shared/argued"
base="$(dirname "$here")"
shared="$base/shared"
if true; then
  "$shared"/tracked <"$shared/input" >"$shared/written"
fi
tool="${TOOL:-$here/../shared/defaulted}"
"$tool"
parts=("$here/../shared/assigned" --flag)
"${parts[@]}"
for part in "$here"/../shared/parts/*.sh; do
  . "$part"
done
source "$(git rev-parse --show-toplevel)/shared/sourced"
EOF
  for file in word chained argued tracked input defaulted assigned parts/one.sh sourced; do
    reruns "$repo/tool" shell "$repo/shared/$file"
  done
  for file in unread named written; do
    skips "$repo/tool" shell "$repo/shared/$file"
  done
  printf '%s\n' '#!/usr/bin/env bash' "cat \"\$(dirname \"\$0\")/../../shared/named\"" >"$repo/tool/lib/show.sh"
  printf '%s\n' '#!/usr/bin/env bash' ". \"\$(dirname \"\$0\")/../lib/show.sh\"" >"$repo/tool/test/run"
  reruns "$repo/tool" shell "$repo/shared/named"

  mkdir -p "$repo/shared/names"
  printf 'one\n' | tee "$repo/shared/names/two.sh" "$repo/shared/names/three.sh" "$repo/shared/names/set.sh" \
    "$repo/shared/names/unread.sh" >/dev/null
  cat >"$repo/tool/names" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for name in two three; do
  . "$ROOT/shared/names/$name.sh"
done
NAME=set
. "$ROOT/shared/names/$NAME.sh"
EOF
  for file in two three set; do
    reruns "$repo/tool" shell "$repo/shared/names/$file.sh"
  done
  skips "$repo/tool" shell "$repo/shared/names/unread.sh"

  printf '%s\n' logs/ made.sh .env >>"$repo/.gitignore"
  mkdir -p "$repo/logs"
  printf 'one\n' | tee "$repo/logs/last.log" "$repo/logs/run" "$repo/shared/made.sh" "$repo/shared/.env" >/dev/null
  cat >"$repo/tool/logs" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
date | tee "$ROOT/logs/last.log"
"$ROOT/logs/run"
. "$ROOT/shared/made.sh"
cat "$ROOT/shared/.env"
EOF
  for file in last.log run; do
    skips "$repo/tool" shell "$repo/logs/$file"
  done
  for file in made.sh .env; do
    reruns "$repo/tool" shell "$repo/shared/$file"
  done

  mkdir -p "$repo/shared/pages" "$repo/shared/lists" "$repo/shared/loads" "$repo/made"
  printf 'made/\n' >>"$repo/.gitignore"
  for file in pages/one.txt lists/one.txt lists/one.md loads/one.sh loads/unread.sh; do
    printf 'one\n' >"$repo/shared/$file"
  done
  printf 'one\n' >"$repo/made/one.txt"
  cat >"$repo/tool/given" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
load() {
  . "$ROOT/shared/loads/$1.sh"
}
load one
cp -R "$ROOT/shared/pages" "$ROOT/made"
cat "$ROOT"/shared/lists/*.txt
EOF
  for file in pages/one.txt lists/one.txt loads/one.sh; do
    reruns "$repo/tool" shell "$repo/shared/$file"
  done
  for file in shared/lists/one.md shared/loads/unread.sh made/one.txt; do
    skips "$repo/tool" shell "$repo/$file"
  done

  for name in added loose; do
    git init -q -b main "$repo/shared/$name"
    printf 'one\n' | tee "$repo/shared/$name/run" "$repo/shared/$name/words.txt" "$repo/shared/$name/unread.txt" \
      "$repo/shared/$name/last.log" >/dev/null
    printf '*.log\n' >"$repo/shared/$name/.gitignore"
  done
  git -C "$repo" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,shared/added
  cat >"$repo/tool/modules" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$ROOT/shared/added/run" >"$ROOT/shared/added/last.log"
"$ROOT/shared/loose/run" | tee "$ROOT/shared/loose/last.log"
cat "$ROOT/shared/added/words.txt" "$ROOT/shared/loose/words.txt"
EOF
  for name in added loose; do
    reruns "$repo/tool" shell "$repo/shared/$name/run"
    reruns "$repo/tool" shell "$repo/shared/$name/words.txt"
    skips "$repo/tool" shell "$repo/shared/$name/unread.txt"
    skips "$repo/tool" shell "$repo/shared/$name/last.log"
  done
  printf '%s\n' "tar -cf \"\$ROOT/made/all.tar\" \"\$ROOT/shared\"" >>"$repo/tool/modules"
  for name in added loose; do
    reruns "$repo/tool" shell "$repo/shared/$name/unread.txt"
    skips "$repo/tool" shell "$repo/shared/$name/last.log"
  done
  rm "$repo/tool/modules"

  printf 'one\n' | tee "$repo/README.md" "$repo/CLAUDE.md" >/dev/null
  mkdir -p "$repo/test"
  printf '%s\n' '#!/usr/bin/env bash' "grep -q one \"\$(dirname \"\$0\")/../README.md\"" >"$repo/test/run"
  chmod +x "$repo/tool/test/run"
  export ROOT_APP=1
  reruns "$repo" shell "$repo/README.md"
  skips "$repo" shell "$repo/CLAUDE.md"
  skips "$repo" shell "$repo/tool/greet"
  printf '%s\n' "\"\$(dirname \"\$0\")/../tool/greet\"" >>"$repo/test/run"
  reruns "$repo" shell "$repo/tool/greet"
  unset ROOT_APP

  printf 'if then fi ( ../shared/unread\n' >"$repo/tool/broken.sh"
  [ "$(cd "$repo/tool" && ../bin/_shell/hashprobe)" != "$(cd "$repo/tool" && ../bin/_shell/hashprobe)" ] ||
    die "a script shfmt cannot read left a hash that repeats"
}
