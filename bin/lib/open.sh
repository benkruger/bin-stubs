#!/usr/bin/env bash

# shellcheck source=apps.sh
. "${BASH_SOURCE[0]%/*}/apps.sh"
# shellcheck source=workspace.sh
. "${BASH_SOURCE[0]%/*}/workspace.sh"
# shellcheck source=script-words.sh
. "${BASH_SOURCE[0]%/*}/script-words.sh"

DEV_SERVERS=(vite astro nuxt @angular/cli webpack-dev-server @rspack/cli @rsbuild/core parcel gatsby @vue/cli-service
  vitepress next)

port_free() {
  local rc=0
  curl --noproxy '*' -s -o /dev/null --max-time 2 "http://127.0.0.1:$1" || rc=$?
  [ "$rc" -ne 7 ] || return 0
  echo "bin/open: port $1 is in use; stop the program there, or give this one another port with --port" >&2
  return 1
}

open_when_up() {
  local url="$1" opener=open tries
  command -v open >/dev/null 2>&1 || opener=xdg-open
  for ((tries = 0; tries < 120; tries++)); do
    kill -0 "$$" 2>/dev/null || return 0
    if curl -s -o /dev/null "$url"; then
      "$opener" "$url"
      return 0
    fi
    sleep 0.5
  done
}

dev_server() {
  local at name
  for at in "$@"; do
    for name in "${DEV_SERVERS[@]}"; do
      if lists_package "$at" "$name"; then
        printf '%s\n' "$name"
        return 0
      fi
    done
  done
  return 1
}

dev_script() {
  node --input-type=module -e "$SCRIPT_WORDS"'
    import { readFileSync } from "node:fs";
    import { basename } from "node:path";
    const { scripts = {} } = JSON.parse(readFileSync(process.argv[1], "utf8"));
    const servers = ["next", "vite", "astro", "nuxt", "nuxi", "ng", "webpack", "webpack-dev-server", "rspack", "rsbuild",
      "parcel", "gatsby", "vue-cli-service", "vitepress"];
    const last = (code, seen) => {
      const words = commands(code).at(-1);
      const tool = words.findIndex((word) => ["npm", "pnpm", "yarn", "bun"].includes(word));
      const at = words.findIndex((word, i) => i > tool && typeof scripts[word] === "string" && !seen.includes(word));
      if (tool < 0 || at < 0 || (words[tool] === "npm" && !words.includes("--", at))) return words;
      return [...words.slice(0, tool), ...last(scripts[words[at]], [...seen, words[at]]), ...words.slice(at + 1)];
    };
    const words = last(scripts.dev ?? "", ["dev"]);
    const server = words.map((word) => basename(word)).find((name) => servers.includes(name));
    const serves = (word, next = "-") => servers.includes(basename(word)) && /^(?:-|(?:dev|develop|serve|server|start)$)/.test(next);
    const holds = (code, seen) => commands(code).some((given) => given.some((word, i) => {
      const inner = /\s/.test(word) ? word : scripts[word.replace(/^npm:/, "")];
      return serves(word, given[i + 1]) || (typeof inner === "string" && !seen.includes(inner) && holds(inner, [...seen, inner]));
    }));
    const found = server ?? (holds(scripts.dev ?? "", [scripts.dev]) ? "elsewhere" : "");
    console.log([found, ...words].join("\n"));
  ' "$1/package.json"
}

script_value() {
  case "$1" in
    *[\`\(\"\\]*) ;;
    *) sh -c "printf '%s' \"$1\"" 2>/dev/null || true ;;
  esac
}

named_port() {
  local word before="" port=""
  for word in "$@"; do
    case "$before" in
      -p | --port) port="$word" ;;
    esac
    case "$word" in
      --port=* | PORT=*) port="${word#*=}" ;;
    esac
    before="$word"
  done
  printf '%s\n' "$port"
}

open_dev_server() {
  local root="$1" server="" word named port script=()
  shift
  while IFS= read -r word; do
    script+=("$word")
  done < <(dev_script "$root")
  server="${script[0]:-}"
  if [ "$server" = elsewhere ]; then
    echo "bin/open: the dev script does not end with its server, so the server would not get 127.0.0.1 and could listen on every network; put the server in the last command, after -- when npm run starts it" >&2
    return 1
  fi
  if [ -z "$server" ] && ! server="$(dev_server "$root" "$(packages_home npm "$root")")"; then
    echo "bin/open: package.json lists no dev server bin/open can keep to 127.0.0.1 (it knows ${DEV_SERVERS[*]})" >&2
    return 1
  fi
  if [ "$server" != next ]; then
    exec npm run dev -- --host 127.0.0.1 --open "$@"
  fi
  named="$(named_port "${script[@]}" "$@")"
  port="$(script_value "$named")"
  if [ -n "$named" ] && [ -z "$port" ]; then
    export PORT="${PORT:-3000}"
    port="$(script_value "$named")"
  fi
  case "$port" in
    "" | *[!0-9]*)
      port="${PORT:-3000}"
      set -- --port "$port" "$@"
      ;;
  esac
  port_free "$port" || return 1
  open_when_up "http://127.0.0.1:$port" &
  exec npm run dev -- --hostname 127.0.0.1 "$@"
}
