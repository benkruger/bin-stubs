#!/usr/bin/env bash

mocha_read() {
  node --input-type=module -e '
    import { existsSync, readFileSync, writeSync } from "node:fs";
    import { createRequire } from "node:module";
    import { basename, join } from "node:path";
    const [before, when] = process.argv.slice(1);
    const require = createRequire(join(process.cwd(), "package.json"));
    const scripts = JSON.parse(readFileSync("package.json", "utf8")).scripts ?? {};
    const commands = (code) => {
      const found = [[]];
      for (const [, a, b, end, c] of code.matchAll(/"([^"]*)"|\x27([^\x27]*)\x27|([;&|]+)|([^\s;&|"\x27]+)/g)) {
        if (end) found.push([]);
        else found.at(-1).push(a ?? b ?? c);
      }
      return found;
    };
    const mochas = (code, passed, seen) => commands(code).flatMap((words, k, all) => {
      const given = k === all.length - 1 ? [...words, ...passed] : words;
      const at = given.findIndex((word) => /^(?:_|ts-)?mocha(?:\.js)?$/.test(basename(word)));
      if (at >= 0) return [given.slice(at + 1)];
      const tool = given.findIndex((word) => ["npm", "pnpm", "yarn", "bun"].includes(word));
      if (tool < 0) return [];
      const rest = given.slice(tool + 1).filter((word) => word !== "--silent" && word !== "-s");
      if (/^run(?:-script)?$/.test(rest[0])) rest.shift();
      const name = rest.shift();
      if (typeof scripts[name] !== "string" || seen.includes(name)) return [];
      return mochas(scripts[name], rest.filter((word) => word !== "--"), [...seen, name]);
    });
    const runs = mochas(scripts.test ?? "", [], ["test"]);
    const home = (require.resolve.paths("mocha") ?? []).map((folder) => join(folder, "mocha")).find((folder) => existsSync(folder));
    const file = home && ["cjs", "js"].map((ext) => join(home, "lib/cli/options." + ext)).find((path) => existsSync(path));
    const said = new Set();
    const say = (setting, note) => {
      if (!said.has(setting) && !before.includes(setting + ",")) writeSync(3, setting + when + note + "\n");
      said.add(setting);
    };
    let heard = "";
    let reading = false;
    if (when) process.stderr.write = (text) => Boolean((heard += text));
    const unread = (why) => say("Mocha cannot read its settings", ": " + why.trim().split("\n")[0]);
    process.on("exit", (code) => {
      if (!reading) return;
      unread(heard.trim() || "its config ended the run with exit code " + code);
      process.exitCode = 0;
    });
    for (const words of file ? runs : []) {
      let options = {};
      reading = true;
      try {
        options = require(file).loadOptions(words);
      } catch (error) {
        unread(String(error?.message ?? error));
      }
      reading = false;
      const limit = [options.timeout].flat().at(-1);
      if (limit !== undefined && Number(limit) !== 2000) {
        say("Mocha runs with timeout " + limit, ", not its default 2000; delete the setting");
      }
      for (const name of ["grep", "fgrep", "invert"]) {
        if (options[name]) say("Mocha runs with " + name, ", which leaves tests out of the run; remove the setting");
      }
    }
  ' "$@"
}

mocha_settings() {
  local plain line
  [ -f package.json ] || return 0
  plain="$(mocha_read "" "" 3>&1 >&2)"
  [ -z "$plain" ] || printf '%s\n' "$plain"
  case "${CI:-}$plain" in
    "" | "Mocha runs with "*) ;;
    *) return 0 ;;
  esac
  while IFS= read -r line; do
    case "$line" in
      "Mocha cannot read "*) echo "bin/test: $line; its limits there are not checked" >&2 ;;
      *) printf '%s\n' "$line" ;;
    esac
  done < <(CI=true mocha_read "$plain" " when CI is set" 3>&1 >/dev/null)
}
