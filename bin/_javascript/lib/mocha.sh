#!/usr/bin/env bash

# shellcheck source=../../lib/script-words.sh
. "${BASH_SOURCE[0]%/*}/../../lib/script-words.sh"
# shellcheck source=../../lib/workspace.sh
. "${BASH_SOURCE[0]%/*}/../../lib/workspace.sh"
# shellcheck source=../../lib/playwright.sh
. "${BASH_SOURCE[0]%/*}/../../lib/playwright.sh"

SCRIPT_RUNS="$SCRIPT_WORDS"'
    import { existsSync, readFileSync, realpathSync, writeSync } from "node:fs";
    import { createRequire } from "node:module";
    import { basename, join, relative, resolve } from "node:path";
    const require = createRequire(join(process.cwd(), "package.json"));
    const scripts = JSON.parse(readFileSync("package.json", "utf8")).scripts ?? {};
    const runs = (runner, code = scripts.test ?? "", passed = []) => commands(code).flatMap((words, k, all) => {
      const given = k === all.length - 1 ? [...words, ...passed] : words;
      const at = given.findIndex((word) => runner.test(word) || runner.test(basename(word)));
      if (at >= 0) return [given.slice(at)];
      const tool = given.findIndex((word) => ["npm", "pnpm", "yarn", "bun"].includes(word));
      if (tool < 0) return [];
      const rest = given.slice(tool + 1);
      if (rest[0] === "run") rest.shift();
      const name = rest.shift();
      if (typeof scripts[name] !== "string") return [];
      return runs(runner, scripts[name], rest.filter((word) => word !== "--"));
    });
    const home = (require.resolve.paths("mocha") ?? []).map((folder) => join(folder, "mocha")).find((folder) => existsSync(folder));
    const file = home && ["cjs", "js"].map((ext) => join(home, "lib/cli/options." + ext)).find((path) => existsSync(path));
    const mochas = file ? runs(/^(?:_|ts-)?mocha$/).map((words) => words.slice(1)) : [];
'

runner_setup_files() {
  node --input-type=module -e "$SCRIPT_RUNS"'
    import { spawnSync } from "node:child_process";
    const own = realpathSync(".");
    const named = new Set();
    const name = (value) => {
      let path;
      try {
        path = realpathSync(require.resolve(resolve(value)));
      } catch {
        return;
      }
      if (!named.has(path)) writeSync(3, relative(own, path) + "\n");
      named.add(path);
    };
    const flags = ["--import", "--require", "-r", "--test-global-setup"];
    const preloads = (words) => words.forEach((word, i) => {
      const at = word.indexOf("=");
      if (flags.includes(word)) name(words[i + 1] ?? "");
      else if (at > 0 && flags.includes(word.slice(0, at))) name(word.slice(at + 1));
    });
    runs(/^(?:node|tsx)$/).forEach(preloads);
    runs(/^NODE_OPTIONS=/).forEach(([word]) => preloads(commands(word.slice(word.indexOf("=") + 1)).flat()));
    const [jest] = process.argv.slice(1);
    for (const [, ...words] of existsSync(jest) ? runs(/^jest(?:\.js)?$/) : []) {
      const { configs = [], globalConfig = {} } = JSON.parse(spawnSync(jest, [...words, "--showConfig"], { encoding: "utf8" }).stdout);
      for (const config of [globalConfig, ...configs]) {
        const { setupFiles, setupFilesAfterEnv, globalSetup, globalTeardown } = config;
        [setupFiles, setupFilesAfterEnv, globalSetup, globalTeardown].flat().filter(Boolean).forEach(name);
      }
    }
    for (const words of mochas) {
      const options = require(file).loadOptions(words);
      [options.require, options.file].flat().filter(Boolean).forEach(name);
    }
    process.exit();
  ' "$(node_bin jest)" 3>&1 >/dev/null 2>&1 || true
}

mocha_read() {
  node --input-type=module -e "$SCRIPT_RUNS"'
    const [before, when] = process.argv.slice(1);
    const said = new Set();
    const say = (setting, note) => {
      if (!said.has(setting) && !before.includes(setting + ",")) writeSync(3, setting + when + note + "\n");
      said.add(setting);
    };
    const unread = (why) => say("Mocha cannot read its settings", ": " + why.trim().split("\n")[0]);
    for (const words of mochas) {
      let options = {};
      try {
        options = require(file).loadOptions(words);
      } catch (error) {
        unread(String(error?.message ?? error));
      }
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
