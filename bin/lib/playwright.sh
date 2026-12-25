#!/usr/bin/env bash

# shellcheck source=apps.sh
. "${BASH_SOURCE[0]%/*}/apps.sh"

PLAYWRIGHT_ROOT_APP=0
if [ "$(pwd -P)" = "$(git rev-parse --show-toplevel 2>/dev/null)" ]; then
  PLAYWRIGHT_ROOT_APP=1
fi

in_sibling_app() {
  local top="${1%%/*}"
  [ "$PLAYWRIGHT_ROOT_APP" -eq 1 ] && [ "$top" != "$1" ] && is_app_dir "$PWD/$top"
}

is_playwright_config() {
  case "${1##*/}" in
    playwright*.config.[jt]s | playwright*.config.[cm][jt]s | *.playwright.config.[jt]s | *.playwright.config.[cm][jt]s) return 0 ;;
    *) return 1 ;;
  esac
}

playwright_home() {
  local dir="$1" top="$2" wanted=""
  while :; do
    if [ -x "$dir/node_modules/.bin/playwright" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
    if [ -z "$wanted" ] && { lists_package "$dir" @playwright/test || lists_package "$dir" playwright; }; then
      wanted="$dir"
    fi
    [ "$dir" != "$top" ] && [ "$dir" != / ] || break
    dir="${dir%/*}"
  done
  [ -z "$wanted" ] || printf 'missing %s\n' "$wanted"
}

playwright_setup_files() {
  local path home out top
  top="$(git rev-parse --show-toplevel)"
  while IFS= read -r path; do
    if ! is_playwright_config "$path" || [ ! -f "$path" ] || in_sibling_app "$path"; then
      continue
    fi
    path="$(pwd -P)/$path"
    home="$(playwright_home "${path%/*}" "$top")"
    [ -x "$home/node_modules/.bin/playwright" ] || continue
    out="$(tmp_dir bin-lib-playwright-setup)"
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
    (cd "$home" && PWTEST_CACHE_DIR="$out/cache" PLAYWRIGHT_TRANSFORM_CACHE_DIR="$out/cache" \
      node_modules/.bin/playwright test --list --config "$out/playwright.config.mjs" >/dev/null 2>&1) || true
    [ ! -f "$out/named" ] || cat "$out/named"
  done < <(git ls-files -z --cached --others --exclude-standard -- . | tr '\0' '\n')
}

playwright_findings() {
  local unit_tests="$1" path root top home out dir seen=""
  local configs=() specs=() homes=() own=()
  while IFS= read -r path; do
    case "${path##*/}" in
      *.spec.* | *.test.*) ;;
      *) is_playwright_config "$path" || continue ;;
    esac
    [ -f "$path" ] || continue
    case "/$path" in
      */node_modules/*) continue ;;
    esac
    ! in_sibling_app "$path" || continue
    if is_playwright_config "$path"; then
      configs+=("$path")
    elif [ -z "$unit_tests" ] || ! "$unit_tests" "$path"; then
      specs+=("$path")
    fi
  done < <(git ls-files -z --cached --others --exclude-standard -- . | tr '\0' '\n')
  [ "${#configs[@]}" -gt 0 ] || return 0
  root="$(pwd -P)"
  top="$(git rev-parse --show-toplevel)"
  for path in "${configs[@]}"; do
    dir="$root/$path"
    home="$(playwright_home "${dir%/*}" "$top")"
    case "$home" in
      missing\ *) printf '%s: Playwright is not installed; install the packages of %s\n' "$path" "${home#missing }/package.json" ;;
    esac
    homes+=("$home")
  done
  for home in "${homes[@]}"; do
    case "$home"$'\n'"$seen" in
      $'\n'* | missing\ * | *$'\n'"$home"$'\n'*) continue ;;
    esac
    seen+="$home"$'\n'
    own=()
    for path in "${!configs[@]}"; do
      [ "${homes[$path]}" != "$home" ] || own+=("${configs[$path]}")
    done
    out="$(tmp_dir bin-lib-playwright)"
    playwright_run "$home" "$out" "${unit_tests:-reach}" "${#own[@]}" "${own[@]}" ${specs[@]+"${specs[@]}"}
  done
}

playwright_run() {
  node --input-type=module -e '
    import { spawn } from "node:child_process";
    import { existsSync, readFileSync, realpathSync, statSync, writeFileSync } from "node:fs";
    import { basename, dirname, join, relative, resolve, sep } from "node:path";
    import { pathToFileURL } from "node:url";
    import { stripVTControlCharacters } from "node:util";
    const [home, out, pick, count, ...paths] = process.argv.slice(1);
    const root = realpathSync(".");
    const cwd = home.startsWith(root + sep) ? home : root;
    const named = paths.slice(0, Number(count));
    const stem = (path) => basename(path).replace(/\.[cm]?[jt]s$/, "");
    const shared = (path) => stem(path) !== "playwright.config"
      && named.some((other) => other !== path && readFileSync(other, "utf8").includes("/" + stem(path)));
    const configs = named.filter((path) => !shared(path));
    const local = (from, source) => {
      const base = resolve(dirname(from), source);
      const bare = base.replace(/\.[cm]?jsx?$/, "");
      const exts = ["ts", "tsx", "mts", "cts", "js", "jsx", "mjs", "cjs"];
      const tries = [base, ...exts.flatMap((ext) => [bare + "." + ext, join(base, "index." + ext)])];
      return tries.find((path) => statSync(path, { throwIfNoEntry: false })?.isFile());
    };
    const reaches = (path, read = new Set()) => {
      if (!path || read.has(path)) return false;
      read.add(path);
      const code = readFileSync(path, "utf8");
      if (code.includes("playwright")) return true;
      const sources = [...code.matchAll(/\b(?:from|import|require)\s*\(?\s*["\x27](\.[^"\x27\n]*)/g)];
      return sources.some(([, source]) => reaches(local(path, source), read));
    };
    const specs = paths.slice(Number(count)).map((path) => realpathSync(path)).filter((path) => pick !== "reach" || reaches(path));
    let runs = 0;
    const list = async (config, extra = {}) => {
      const cache = join(out, extra.CI ? "cache-ci" : "cache");
      const report = join(out, "list-" + runs++ + ".json");
      const run = spawn(join(home, "node_modules/.bin/playwright"), ["test", "--list", "--reporter=json", "--output", join(out, "results"), "--config", config], {
        cwd,
        stdio: ["ignore", "pipe", "pipe"],
        env: { ...process.env, ...extra, PWTEST_CACHE_DIR: cache, PLAYWRIGHT_TRANSFORM_CACHE_DIR: cache, PLAYWRIGHT_JSON_OUTPUT_NAME: report, PLAYWRIGHT_JSON_OUTPUT_FILE: report },
      });
      const printed = ["", ""];
      [run.stderr, run.stdout].forEach((stream, k) => stream.on("data", (data) => (printed[k] += data)));
      await new Promise((done) => run.on("error", ({ message }) => done((printed[0] += message))).on("close", done));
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
        "const ignores = (one) => one.respectGitIgnore ?? own.respectGitIgnore ?? !(one.testDir || own.testDir);",
        "const placed = (one) => ({ testDir: one.testDir ? at(one.testDir) : testDir, respectGitIgnore: ignores(one) });",
        "const projects = (own.projects ?? [{}]).map((one) => ({ ...open(one), ...placed(one) }));",
        "const testMatch = " + JSON.stringify(exact) + ".map((path) => new RegExp(path));",
        "projects.push({ name: \"every spec\", testDir: " + JSON.stringify(root) + ", testMatch, testIgnore: [] });",
        "export default { ...open(own), testDir, projects, ...(own.tsconfig ? { tsconfig: at(own.tsconfig) } : {}) };",
      ].join("\n") + "\n");
      return file;
    };
    const read = [];
    for (const config of configs) {
      const path = relative(cwd, resolve(config));
      const [here, inCi] = await Promise.all([list(path), process.env.CI ? undefined : list(path, { CI: "true" })]);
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
    const file = (test) => test.slice(0, test.lastIndexOf(":"));
    const seen = new Set(read.flatMap(({ tests }) => [...tests]));
    const files = new Set([...seen].map(file));
    const missed = new Set();
    for (const { config, tests, folders, extra } of read.length === configs.length ? read : []) {
      const own = new Set([...tests].map(file));
      const wanted = specs.filter((spec) => (own.has(spec) || !files.has(spec)) && folders.some((folder) => spec.startsWith(folder + sep)));
      if (wanted.length === 0 && own.size === 0) continue;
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
  findings="$(playwright_findings "${1:-}")" || return 1
  [ -n "$findings" ] || return 0
  while IFS= read -r msg; do
    echo "bin/test: $msg" >&2
  done <<<"$findings"
  return 1
}
