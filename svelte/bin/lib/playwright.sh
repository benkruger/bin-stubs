#!/usr/bin/env bash

PLAYWRIGHT=node_modules/.bin/playwright

is_playwright_config() {
  case "${1##*/}" in
    playwright*.config.[jt]s | playwright*.config.[cm][jt]s) [ -f "$1" ] ;;
    *) return 1 ;;
  esac
}

playwright_setup_files() {
  local path out
  [ -x "$PLAYWRIGHT" ] || return 0
  while IFS= read -r path; do
    is_playwright_config "$path" || continue
    path="$(pwd -P)/$path"
    out="$(tmp_dir)"
    node -e '
      const [path, named, own] = process.argv.slice(1);
      console.log([
        "import * as loaded from " + JSON.stringify(require("node:url").pathToFileURL(path).href) + ";",
        "import { existsSync, realpathSync, writeFileSync } from \"node:fs\";",
        "import { createRequire } from \"node:module\";",
        "import { dirname, relative, resolve } from \"node:path\";",
        "const [path, named, own] = " + JSON.stringify([path, named, own]) + ";",
        "let config = loaded;",
        "while (config.default) config = config.default;",
        "const files = [config.globalSetup, config.globalTeardown].flat().filter(Boolean).map((name) => {",
        "  const file = resolve(dirname(path), name);",
        "  return relative(own, realpathSync(existsSync(file) ? file : createRequire(path).resolve(name)));",
        "});",
        "writeFileSync(named, files.map((file) => file + \"\\n\").join(\"\"));",
        "process.exit();",
      ].join("\n"));
    ' "$path" "$out/named" "$(pwd -P)" >"$out/playwright.config.mjs"
    PWTEST_CACHE_DIR="$out/cache" PLAYWRIGHT_TRANSFORM_CACHE_DIR="$out/cache" \
      "$PLAYWRIGHT" test --list --config "$out/playwright.config.mjs" >/dev/null 2>&1 || true
    [ ! -f "$out/named" ] || cat "$out/named"
  done < <(files_in .)
}

playwright_findings() {
  local path configs=() specs=()
  while IFS= read -r path; do
    if is_playwright_config "$path"; then
      configs+=("$path")
    elif [[ "${path##*/}" == *.@(spec|test).* ]] && [ -f "$path" ] && ! is_test "$path"; then
      specs+=("$path")
    fi
  done < <(files_in .)
  [ "${#configs[@]}" -gt 0 ] || return 0
  if [ ! -x "$PLAYWRIGHT" ]; then
    echo "${configs[0]}: this app has no Playwright; add @playwright/test as a dev dependency"
    return 0
  fi
  playwright_run "$(tmp_dir)" "${#configs[@]}" "${configs[@]}" ${specs[@]+"${specs[@]}"}
}

playwright_run() {
  node --input-type=module -e '
    import { spawn } from "node:child_process";
    import { existsSync, readFileSync, realpathSync, writeFileSync } from "node:fs";
    import { dirname, join, resolve, sep } from "node:path";
    import { pathToFileURL } from "node:url";
    import { stripVTControlCharacters } from "node:util";
    const [out, count, ...paths] = process.argv.slice(1);
    const root = realpathSync(".");
    const configs = paths.slice(0, Number(count));
    const specs = paths.slice(Number(count)).map((path) => realpathSync(path));
    let runs = 0;
    const list = async (config, extra = {}) => {
      const cache = join(out, extra.CI ? "cache-ci" : "cache");
      const report = join(out, "list-" + runs++ + ".json");
      const run = spawn("node_modules/.bin/playwright", ["test", "--list", "--reporter=json", "--output", join(out, "results"), "--config", config], {
        stdio: ["ignore", "pipe", "pipe"],
        env: { ...process.env, ...extra, PWTEST_CACHE_DIR: cache, PLAYWRIGHT_TRANSFORM_CACHE_DIR: cache, PLAYWRIGHT_JSON_OUTPUT_NAME: report, PLAYWRIGHT_JSON_OUTPUT_FILE: report },
      });
      const printed = ["", ""];
      [run.stderr, run.stdout].forEach((stream, k) => stream.on("data", (data) => (printed[k] += data)));
      await new Promise((done) => run.on("close", done));
      const found = existsSync(report) ? JSON.parse(readFileSync(report, "utf8")) : { errors: [{ message: printed.join("") }] };
      const errors = (found.errors ?? []).filter(({ message }) => !/No tests found/.test(message));
      const tests = new Set();
      const walk = (suite) => {
        for (const { file, line } of suite.specs ?? []) tests.add(realpathSync(resolve(found.config.rootDir, file)) + ":" + line);
        (suite.suites ?? []).forEach(walk);
      };
      (found.suites ?? []).forEach(walk);
      return { errors, tests, config: found.config };
    };
    const say = (text) => console.log(text);
    const brief = (text) => {
      const lines = stripVTControlCharacters(text).split("\n").map((line) => line.trim()).filter(Boolean);
      return lines.find((line) => /^\w*(?:Error|Exception)\b/.test(line)) ?? lines[0] ?? "it stopped without a word";
    };
    const whole = (config, spec) => {
      const file = join(out, "whole-" + runs + ".mjs");
      const exact = spec.map((path) => "^" + path.replace(/[^\w\s-]/g, "\\$&") + "$");
      writeFileSync(file, [
        "import * as loaded from " + JSON.stringify(pathToFileURL(resolve(config)).href) + ";",
        "import { resolve } from \"node:path\";",
        "const at = (path) => resolve(" + JSON.stringify(dirname(resolve(config))) + ", path);",
        "let own = loaded;",
        "while (own.default) own = own.default;",
        "const open = ({ grep, grepInvert, shard, dependencies, teardown, globalSetup, globalTeardown, webServer, reporter, ...rest }) => rest;",
        "const testDir = at(own.testDir ?? \".\");",
        "const placed = (one) => ({ testDir: one.testDir ? at(one.testDir) : testDir, respectGitIgnore: !(one.testDir || own.testDir) });",
        "const projects = (own.projects ?? [{}]).map((one) => ({ ...open(one), ...placed(one) }));",
        "const testMatch = " + JSON.stringify(exact) + ".map((path) => new RegExp(path));",
        "projects.push({ name: \"every spec\", testDir: " + JSON.stringify(root) + ", testMatch, testIgnore: [] });",
        "export default { ...open(own), testDir, projects, ...(own.tsconfig ? { tsconfig: at(own.tsconfig) } : {}) };",
      ].join("\n") + "\n");
      return file;
    };
    const read = [];
    for (const config of configs) {
      const [here, inCi] = await Promise.all([list(config), process.env.CI ? undefined : list(config, { CI: "true" })]);
      for (const { message } of here.errors) say(config + ": Playwright cannot list its tests: " + brief(message));
      if (here.errors.length === 0 && inCi?.errors.length > 0) {
        console.error("bin/test: " + config + ": Playwright cannot list its tests when CI is set: " + brief(inCi.errors[0].message) + "; its limits there are not checked");
      }
      const said = new Set();
      for (const [run, when] of [[here, ""], [inCi, " when CI is set"]]) {
        if (!run?.config || (run === inCi && run.errors.length > 0)) continue;
        const limits = new Set(run.config.projects.map(({ timeout }) => timeout).filter((limit) => limit !== 30000));
        const found = [...limits].map((limit) => ["timeout " + limit, ", not its default 30000"]);
        if (run.config.globalTimeout) found.push(["globalTimeout " + run.config.globalTimeout, ""]);
        for (const [setting, note] of found) {
          if (!said.has(setting)) say(config + ": Playwright runs with " + setting + when + note + "; delete the setting");
          said.add(setting);
        }
      }
      const { tests, config: settings } = inCi?.errors.length === 0 ? inCi : here;
      if (here.errors.length > 0) continue;
      const folders = settings.projects.map(({ testDir }) => (existsSync(testDir) ? realpathSync(testDir) : testDir));
      read.push({ config, tests, folders, extra: settings === inCi?.config ? { CI: "true" } : {} });
    }
    const seen = new Set(read.flatMap(({ tests }) => [...tests]));
    const missed = new Set();
    for (const { config, tests, folders, extra } of read.length === configs.length ? read : []) {
      const wanted = specs.filter((spec) => folders.some((folder) => spec.startsWith(folder + sep)));
      if (wanted.length === 0 && tests.size === 0) continue;
      const { errors, tests: all } = await list(whole(config, wanted), extra);
      for (const { message } of errors) say(config + ": Playwright cannot list the tests it leaves out: " + brief(message));
      for (const test of all) {
        if (!seen.has(test)) missed.add(test);
      }
    }
    for (const test of missed) say("Playwright never runs " + test.slice(root.length + 1) + "; remove the setting that leaves it out");
  ' "$@"
}

playwright_held() {
  local findings msg
  findings="$(playwright_findings)" || exit 1
  while IFS= read -r msg; do
    [ -z "$msg" ] || short "$msg"
  done <<<"$findings"
}
