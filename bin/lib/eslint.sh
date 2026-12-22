#!/usr/bin/env bash

eslint_files() {
  local logs rc=0
  logs="$(tmp_dir bin-lib-eslint)"
  node --input-type=module -e '
    import { readFileSync, writeSync } from "node:fs";
    import { extname } from "node:path";
    import { inspect } from "node:util";
    const { ESLint } = await import("eslint");
    const prettier = await import("prettier");
    const files = process.argv.slice(1);
    const eslint = new ESLint();
    const kinds = [
      { name: "@eslint/js", exts: ["js", "mjs", "cjs", "jsx", "ts", "tsx", "mts", "cts"], configs: (js) => [js.configs.recommended] },
      { name: "typescript-eslint", exts: ["ts", "tsx", "mts", "cts"], configs: (ts) => ts.configs.recommended },
      { name: "@eslint/json", exts: ["json", "jsonc", "json5"], family: true, configs: (json) => [{ ...json.configs.recommended, language: "json/json" }] },
      { name: "@eslint/css", exts: ["css"], family: true, configs: (css) => [{ ...css.configs.recommended, language: "css/css" }] },
    ];
    const component = [
      { name: "@eslint/js", configs: (js) => [js.configs.recommended] },
      { name: "eslint-plugin-svelte", configs: (svelte) => svelte.configs.recommended },
    ].map((kind) => ({ ...kind, exts: ["svelte"] }));
    const offOnly = (config) => ({ ...config, rules: Object.fromEntries(Object.entries(config.rules ?? {}).filter(([, level]) => level === "off")) });
    const typed = [component[0], {
      ...kinds[1],
      exts: ["svelte"],
      configs: (ts) => ts.configs.recommended.map((config) => (config.files ? offOnly(config) : config)),
    }, component[1]];
    const kindsOf = (file) => {
      if (extname(file) !== ".svelte") return kinds;
      return /<script\b[^>]*\blang=["\x27]?ts\b/.test(readFileSync(file, "utf8")) ? typed : component;
    };
    for (const kind of [...kinds, ...typed]) {
      kind.plugin = (await import(kind.name).catch(() => ({}))).default;
    }
    const baselines = new Map([kinds, component, typed].map((set) => [set, new ESLint({
      overrideConfigFile: true,
      overrideConfig: set
        .filter((kind) => kind.plugin)
        .flatMap((kind) => kind.configs(kind.plugin).map((config) => ({ ...config, files: kind.exts.map((ext) => "**/*." + ext) }))),
    })]));
    const linted = files.filter((file) => extname(file) !== ".html");
    let failed = false;
    const report = (line) => {
      writeSync(3, line + "\n");
      failed = true;
    };
    try {
      for (const file of files) {
        const options = await prettier.resolveConfig(file);
        const info = await prettier.getFileInfo(file, {
          resolveConfig: true,
          ignorePath: [".gitignore", ".prettierignore"],
          plugins: options?.plugins ?? [],
        });
        if (info.ignored || info.inferredParser === null || options?.requirePragma || options?.checkIgnorePragma) {
          report(file + ": no formatter (Prettier)");
        }
        if (extname(file) === ".html") continue;
        const ignored = await eslint.isPathIgnored(file);
        const config = ignored ? undefined : await eslint.calculateConfigForFile(file);
        if (Object.keys(config?.rules ?? {}).length === 0) {
          report(file + ": no linter (no ESLint rules apply)");
        }
        const set = kindsOf(file);
        const own = set.flatMap((kind) => (kind.name === "eslint-plugin-svelte" ? Object.values(kind.plugin?.processors ?? {}) : []));
        if (config?.processor && !own.includes(config.processor)) {
          report(file + ": ESLint runs a processor on it");
        }
        const needs = set.filter((kind) => kind.exts.includes(extname(file).slice(1)));
        for (const kind of needs.filter((need) => !need.plugin)) {
          report(file + ": ESLint needs " + kind.name + " for its recommended rules");
        }
        if (config && needs.length > 0 && needs.every((need) => need.plugin)) {
          const base = await baselines.get(set).calculateConfigForFile(file);
          const rules = config.rules ?? {};
          const off = Object.entries(base?.rules ?? {})
            .filter(([id, [level]]) => level > 0 && !(rules[id]?.[0] > 0) && !(rules["@typescript-eslint/" + id]?.[0] > 0))
            .map(([id]) => id);
          if (off.length > 0) {
            report(file + ": recommended ESLint rules not on: " + off.join(", "));
          }
          const languages = needs.flatMap((need) => (need.family ? Object.values(need.plugin.languages ?? {}) : []));
          if (![base?.language, ...languages].includes(config.language)) {
            report(file + ": ESLint parses it as another language");
          }
        }
      }
    } catch (error) {
      writeSync(3, inspect(error) + "\n");
      failed = true;
    }
    process.on("exit", () => {
      if (failed && !process.exitCode) process.exitCode = 1;
    });
    if (linted.length > 0) {
      const manifest = new URL(import.meta.resolve("eslint/package.json"));
      const { bin } = JSON.parse(readFileSync(manifest, "utf8"));
      process.argv = [process.argv[0], "eslint", "--max-warnings=0", ...linted];
      await import(new URL(typeof bin === "string" ? bin : bin.eslint, manifest));
    }
  ' "$@" >"$logs/out" 2>"$logs/err" 3>"$logs/pre" || rc=1
  cat "$logs/pre" >&2
  cat "$logs/out"
  cat "$logs/err" >&2
  return "$rc"
}
