#!/usr/bin/env bash

# shellcheck source=gated.sh
. "$(dirname "${BASH_SOURCE[0]}")/gated.sh"

eslint_files() {
  local logs rc=0 generated
  logs="$(tmp_dir bin-lib-eslint)"
  generated="$(marked_files linguist-generated "$@")" || return 1
  GENERATED="$generated" node --input-type=module -e '
    import { readFileSync, writeSync } from "node:fs";
    import { extname } from "node:path";
    import { inspect } from "node:util";
    const { ESLint, Linter } = await import("eslint");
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
    const linted = new Set(files);
    const formatted = new Set(["html", "yaml", "scss", "less", "graphql", "glimmer", "mdx", "json"]);
    const generated = new Set(process.env.GENERATED.split("\n"));
    const comments = {
      create: ({ sourceCode, report: found }) => ({
        Program: () => sourceCode.getAllComments().filter(({ type }) => type !== "Shebang")
          .forEach(({ loc }) => found({ loc, message: "comment" })),
      }),
    };
    const commentLines = (file, { languageOptions }) => {
      const { project, projectService, programs, ...parserOptions } = languageOptions?.parserOptions ?? {};
      const found = new Linter({ configType: "flat" }).verify(readFileSync(file, "utf8"), [{
        files: ["**/*.*"],
        languageOptions: { ...languageOptions, parserOptions },
        linterOptions: { noInlineConfig: true, reportUnusedDisableDirectives: "off" },
        plugins: { gate: { rules: { comments } } },
        rules: { "gate/comments": "error" },
      }], { filename: file });
      return new Set(found.map(({ line, ruleId, message }) =>
        line + ": " + (ruleId ? "a comment; only a shebang may stay" : "comments not checked: " + message)));
    };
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
        const ignored = info.inferredParser === "html" || await eslint.isPathIgnored(file);
        const config = ignored ? undefined : await eslint.calculateConfigForFile(file);
        const set = kindsOf(file);
        if (Object.keys(config?.rules ?? {}).length === 0) {
          if (formatted.has(info.inferredParser) && !set.some((kind) => kind.exts.includes(extname(file).slice(1)))) {
            linted.delete(file);
            continue;
          }
          report(file + ": no linter (no ESLint rules apply)");
        }
        const own = set.flatMap((kind) => (kind.name === "eslint-plugin-svelte" ? Object.values(kind.plugin?.processors ?? {}) : []));
        if (config?.processor && !own.includes(config.processor)) {
          report(file + ": ESLint runs a processor on it");
        }
        const needs = set.filter((kind) => kind.exts.includes(extname(file).slice(1)));
        for (const kind of needs.filter((need) => !need.plugin)) {
          report(file + ": ESLint needs " + kind.name + " for its recommended rules");
        }
        if (config && kinds[0].exts.includes(extname(file).slice(1)) && !generated.has(file)) {
          for (const line of commentLines(file, config)) {
            report(file + ":" + line);
          }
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
    if (linted.size > 0) {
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
