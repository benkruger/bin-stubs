#!/usr/bin/env bash

imported_files() {
  node --expose-internals - "$@" <<'JS'
const { spawnSync } =require("node:child_process");
const fs = require("node:fs");
const { createRequire } = require("node:module");
const path = require("node:path");

const app = fs.realpathSync(".");
const split = process.argv.indexOf("--");
const leftOut = process.argv.slice(2, split).map((name) => path.join(app, name));
const configs = process.argv.slice(split + 1);
const packages = createRequire(path.join(app, "package.json"));
const SCRIPT = /\.(?:[cm]?[jt]sx?|svelte)$/;
const PLAIN = /\.[cm]?js$/;
const STYLE = /\.(?:css|scss|sass|less|pcss|postcss)$/;
const CONFIG =/\.config\.[cm]?[jt]s$/;
const PRETTIER = /(?:^|\/)(?:package\.json|\.prettierrc(?:\.(?:json|ya?ml))?)$/;
const DECLARED =/\.d\.(?:[^./]+\.)?[cm]?ts$/;
const ENDINGS = ["", ".js", ".mjs", ".cjs", ".jsx", ".ts", ".tsx", ".mts", ".cts", ".svelte", ".svelte.js", ".svelte.ts", ".json",
  ".d.ts", ".d.mts", ".d.cts"];

const within = (file, folder) => file === folder || file.startsWith(folder + path.sep);
const outside = (file) => !within(file, app) || leftOut.some((left) => within(file, left));
const isFile = (file) => stat(file)?.isFile() ?? false;
const isFolder = (file) => stat(file)?.isDirectory() ?? false;

const top = fs.realpathSync(spawnSync("git", ["rev-parse", "--show-toplevel"]).stdout?.toString().trim() || app);
const others = (process.env.OTHER_CHECKOUTS ?? "").split("\n").filter(Boolean);
const foreign = (file) => {
  const [owner] = [top, ...others].filter((checkout) => within(file, checkout)).sort((a, b) => b.length - a.length);
  return owner !== undefined && owner !== top;
};

function stat(file) {
  try {
    return foreign(path.resolve(file)) ? undefined : fs.statSync(file, { throwIfNoEntry: false });
  } catch {
    return undefined;
  }
}

function installed(name) {
  try {
    return packages(name);
  } catch {
    return undefined;
  }
}

function listed(folder) {
  const args = ["-C", folder, "ls-files", "-z", "--cached", "--others", "--exclude-standard"];
  const { status, stdout } = spawnSync("git", args, { maxBuffer: 2 ** 30, stdio: ["ignore", "pipe", "ignore"] });
  const files = status === 0 ? stdout.toString().split("\0").filter(Boolean).map((name) => path.resolve(folder, name)) : [];
  return files.flatMap((file) => (stat(path.join(file, ".git")) ? listed(file) : [file]));
}

let tracked;
function isTracked(file) {
  tracked ??= new Set(listed(top));
  return tracked.has(fs.realpathSync(file));
}

function aliasLeaves(config, seen = new Set()) {
  if (seen.has(config) || !isFile(config)) return false;
  seen.add(config);
  const text = fs.readFileSync(config, "utf8");
  const strings = (part) => [...part.matchAll(/"([^"]*)"/g)].map(([, name]) => name.replace("${configDir}", app));
  const [, base] = text.match(/"baseUrl"\s*:\s*("[^"]*")/) ?? [];
  const from = path.resolve(path.dirname(config), ...strings(base ?? ""));
  if (base && outside(from)) return true;
  const [paths] = text.match(/"paths"\s*:\s*\{(?:"[^"]*"|[^"}])*/) ?? [""];
  const targets = [...paths.matchAll(/\[([^\]]*)\]/g)].flatMap(([, list]) => strings(list));
  if (targets.some((target) => outside(path.resolve(from, target)))) return true;
  const [, parents = ""] = text.match(/"extends"\s*:\s*(\[[^\]]*\]|"[^"]*")/) ?? [];
  const next = strings(parents).filter((name) => /^[./]/.test(name)).map((name) => path.resolve(path.dirname(config), name));
  return next.some((file) => aliasLeaves(file, seen) || aliasLeaves(`${file}.json`, seen));
}

let alias;
function aliases() {
  alias ??= readAlias(path.join(app, "tsconfig.json"));
  return alias;
}

function leavingHeads({ baseUrl, pathsBasePath, paths = {} }) {
  const from = baseUrl ?? pathsBasePath ?? app;
  const leaves = (target) => outside(path.resolve(from, target)) && !target.includes("node_modules/");
  const heads = Object.keys(paths).filter((key) => paths[key].some(leaves)).map((key) => key.replace(/\*.*$/, ""));
  const beside = baseUrl && outside(baseUrl) && isFolder(baseUrl) ? fs.readdirSync(baseUrl) : [];
  return [...heads, ...beside.filter((name) => !/^(?:\.|node_modules$)/.test(name)).map((name) => name.replace(/\..*$/, ""))];
}

function readAlias(config) {
  const none = { mentioned: () => false, find: () => undefined };
  const ts = aliasLeaves(config) ? installed("typescript") : undefined;
  if (!ts?.resolveModuleName) return none;
  const raw = ts.readConfigFile(config, ts.sys.readFile).config;
  const { options } = ts.parseJsonConfigFileContent(raw, { ...ts.sys, readDirectory: () => [] }, app);
  const heads = leavingHeads(options);
  const quotes = heads.flatMap((head) => [`"${head}`, `'${head}`, `\`${head}`]);
  const cache = ts.createModuleResolutionCache(app, (name) => name, options);
  const find = (name, file) => {
    if (!heads.some((head) => name.startsWith(head))) return undefined;
    const { resolvedModule, failedLookupLocations = [] } = ts.resolveModuleName(name, file, options, ts.sys, cache);
    const tried = failedLookupLocations.map((place) => place.replace(/(?:\.d)?\.[cm]?[jt]sx?$/, ""));
    const hit = resolvedModule?.resolvedFileName ?? tried.find(isFile);
    return hit?.includes("/node_modules/") ? undefined : hit;
  };
  return { mentioned: (text) => quotes.some((quote) => text.includes(quote)), find };
}

function mayLeave(file, text) {
  return pathLeaves(file, text) || (SCRIPT.test(file) && aliases().mentioned(text));
}

function pathLeaves(file, text) {
  if (outside(file)) return STYLE.test(file) || /["'`]\.\.?(?:\/|["'`])/.test(text);
  const depth = CONFIG.test(file) ? 0 : path.relative(app, path.dirname(file)).split(path.sep).filter(Boolean).length;
  return text.includes(`${"../".repeat(depth)}..`) || leftOut.some((left) => text.includes(path.basename(left)));
}

function esTree(text) {
  const { parse } = require("internal/deps/acorn/acorn/dist/acorn");
  const options = { ecmaVersion: "latest", allowHashBang: true, allowReturnOutsideFunction: true };
  try {
    return parse(text, { ...options, sourceType: "module" });
  } catch {
    return parse(text, { ...options, sourceType: "script" });
  }
}

function compiled(file, text) {
  const ts = installed("typescript");
  if (ts?.transpileModule) {
    const { ScriptTarget: { ES2022: target }, ModuleKind: { ESNext: module }, JsxEmit: { React: jsx } } = ts;
    const compilerOptions = { target, module, jsx, experimentalDecorators: true };
    return ts.transpileModule(text, { fileName: file, compilerOptions }).outputText;
  }
  const result = packages("rolldown/utils").transformSync(file, text);
  if (result.errors.length > 0) throw result.errors[0];
  return result.code;
}

async function treeOf(file, text) {
  if (file.endsWith(".svelte")) {
    const { parse, preprocess } = packages("svelte/compiler");
    const { code } = await preprocess(text, { style: () => ({ code: "" }) });
    return parse(code, { modern: true });
  }
  if (PLAIN.test(file)) {
    try {
      return esTree(text);
    } catch {
      return esTree(compiled(file, text));
    }
  }
  return esTree(compiled(file, text));
}

function* nodes(root) {
  const queue = [root];
  const seen = new Set();
  while (queue.length > 0) {
    const node = queue.pop();
    if (seen.has(node)) continue;
    seen.add(node);
    if (typeof node.type === "string") yield node;
    for (const value of Object.values(node)) {
      if (value && typeof value === "object") queue.push(value);
    }
  }
}

function spelled(node) {
  if (node?.type === "Literal" && typeof node.value === "string") return { text: node.value, whole: true };
  if (node?.type === "TemplateLiteral") return { text: node.quasis[0].value.cooked, whole: node.expressions.length === 0 };
  if (node?.type === "BinaryExpression" && node.operator === "+") return { text: spelled(node.left)?.text ?? "", whole: false };
  if (node?.type === "TSLiteralType") return spelled(node.literal);
  return undefined;
}

function globbed(node) {
  const patterns = node?.type === "ArrayExpression" ? node.elements : [node];
  return patterns.map(spelled).filter((one) => one && !one.text.startsWith("!"))
    .map(({ text }) => ({ text: text.replace(/[*?{[(].*$/s, ""), whole: !/[*?{[(]/.test(text) }));
}

function named(node) {
  switch (node.type) {
    case "ImportDeclaration":
    case "ExportNamedDeclaration":
    case "ExportAllDeclaration":
    case "ImportExpression":
      return [spelled(node.source)];
    case "TSImportType":
      return [spelled(node.argument ?? node.source)];
    case "TSExternalModuleReference":
      return [spelled(node.expression)];
    case "CallExpression": {
      const { callee, arguments: [first] } = node;
      const member = callee.type === "MemberExpression" ? callee : undefined;
      if (callee.name === "require" || member?.object.name === "require") return [spelled(first)];
      if (member?.object.type === "MetaProperty" && member.property.name === "glob") return globbed(first);
      return [];
    }
    default:
      return [];
  }
}

function quoted(text) {
  const found = text.matchAll(/(["'`])(\.\.?\/(?:(?!\1)[^\n])*)\1/g);
  return [...found].map(([, , inside]) => {
    const [head] = inside.split("${");
    return { text: head, whole: head === inside, guessed: true };
  });
}

function sharedConfig(file, text) {
  const spec = file.endsWith("package.json") ? /"prettier"\s*:\s*"([^"]+)"/ : /^\s*["']?([^\s"'{:]+)["']?\s*$/;
  const [, name] = text.match(spec) ?? [];
  return name ? [{ text: name, whole: true }] : [];
}

function styleReads(file, text) {
  const bare = text.replace(/("[^"\n]*"|'[^'\n]*')|\/\*[\s\S]*?\*\//g, (_, string) => string ?? "");
  const loaded = /@(?:import|use|forward|plugin|config|reference)\s+(?:\([^)]*\)\s*)?(?:url\(\s*)?(["']?)([^"'()\s;]+)\1/g;
  const scanned = [/@source\s+(["']?)([^"'()\s;]+)\1/g, /\b(?:url|source)\(\s*(["']?)([^"'()\s]+)\1\s*\)/g];
  const beside = (name) => outside(file) && isFile(path.join(path.dirname(file), name));
  return [loaded, ...scanned].flatMap((rule) => [...bare.matchAll(rule)].map(([, , name]) => ({ name, scanned: rule !== loaded })))
    .filter(({ name }) => /^\.\.?(?:\/|$)/.test(name) || beside(name))
    .map((one) => ({ text: one.name.replace(/[*?{[].*$/s, ""), pattern: one.name, scanned: one.scanned, style: true }));
}

function matching(files, folder, pattern) {
  if (!path.matchesGlob || /\{[^}]*\.\./.test(pattern)) return files;
  const matches = (name) => name !== "." && (path.matchesGlob(name, pattern) || matches(path.dirname(name)));
  return files.filter((file) => matches(path.relative(folder, file)));
}

async function specifiers(file, text) {
  if (STYLE.test(file)) return styleReads(file, text);
  if (PRETTIER.test(file)) return sharedConfig(file, text).filter((one) => /^\.\.?\//.test(one.text));
  const found = [];
  const byAlias = (names) => names.map((name) => aliases().find(name, file)).filter(Boolean).map((hit) => ({ hit }));
  if (!file.endsWith(".svelte") && !pathLeaves(file, text)) {
    return byAlias(installed("typescript").preProcessFile(text, true, true).importedFiles.map(({ fileName }) => fileName));
  }
  if (!PLAIN.test(file) && !file.endsWith(".svelte")) {
    const seen = installed("typescript")?.preProcessFile?.(text, true, true);
    for (const { fileName } of seen?.importedFiles ?? []) found.push({ text: fileName, whole: true });
    for (const { fileName } of seen?.referencedFiles ?? []) {
      found.push({ text: /^\.\.?\//.test(fileName) ? fileName : `./${fileName}`, whole: true });
    }
  }
  const styles = file.endsWith(".svelte") ? [...text.matchAll(/<style\b[^>]*>([\s\S]*?)<\/style>/g)] : [];
  for (const [, style] of styles) found.push(...styleReads(file, style));
  const tree = DECLARED.test(file) ? undefined : await treeOf(file, text).catch(() => undefined);
  if (!tree) return [...found, ...quoted(text)].filter((one) => /^\.\.?\//.test(one.text));
  for (const node of nodes(tree)) {
    found.push(...named(node));
    const { text: said, whole } = spelled(node) ?? {};
    if (whole) found.push({ text: said, whole, guessed: true, exact: true });
  }
  const relative = (one) => /^\.\.?(?:\/|$)/.test(one.text);
  const names = found.filter((one) => one && !relative(one) && one.whole && !one.guessed).map((one) => one.text);
  return [...found.filter((one) => one && relative(one)), ...byAlias(names)];
}

function entries(manifest) {
  try {
    const { svelte, module: esm, main, types, typings } = JSON.parse(fs.readFileSync(manifest, "utf8"));
    return [svelte, esm, main, types, typings];
  } catch {
    return [];
  }
}

function resolved(target) {
  const swapped = target.replace(/\.([cm]?)js(x?)$/, ".$1ts$2");
  for (const base of new Set([target, swapped])) {
    const hit = ENDINGS.map((ending) => base + ending).find(isFile);
    if (hit) return [hit];
  }
  if (!isFolder(target)) return [];
  const manifest = path.join(target, "package.json");
  const files = isFile(manifest) ? [manifest] : [];
  for (const entry of [...entries(manifest), "index"]) {
    if (typeof entry !== "string") continue;
    const hit = ENDINGS.map((ending) => path.join(target, entry) + ending).find(isFile);
    if (hit) files.push(hit);
  }
  return files;
}

function guessed(file, { text, whole, exact }) {
  if (!whole) {
    const folder = path.resolve(path.dirname(file), text.replace(/[^/]*$/, ""));
    return { files: isFolder(folder) && !within(app, folder) ? listed(folder) : [] };
  }
  for (const target of [path.resolve(path.dirname(file), text), path.resolve(app, text)]) {
    if (!outside(target)) continue;
    if (CONFIG.test(file) && isFolder(target) && !within(app, target)) return { files: listed(target) };
    const files = (exact ? [target].filter(isFile) : resolved(target)).filter(isTracked);
    if (files.length > 0) return { files };
  }
  return {};
}

function styled(file, { text, pattern }) {
  const target = path.resolve(path.dirname(file), text);
  const whole = text === pattern;
  const folder = whole || text.endsWith("/") ? target : path.dirname(target);
  if (!whole && isFolder(folder)) {
    return { files: matching(listed(folder), folder, pattern.slice(text.lastIndexOf("/") + 1)) };
  }
  if (isFolder(folder)) return { files: listed(folder) };
  const names = [path.basename(target), `_${path.basename(target)}`];
  const tries = names.flatMap((name) => ["", ".css", ".scss", ".sass", ".less"].map((ending) => name + ending));
  const hit = tries.map((name) => path.join(path.dirname(target), name)).find(isFile);
  return hit ? { files: [hit] } : { missing: target };
}

function reached(file, one) {
  if (one.hit) return { files: [one.hit] };
  if (one.guessed) return guessed(file, one);
  if (one.style) return styled(file, one);
  const { text, whole } = one;
  const target = path.resolve(path.dirname(file), text);
  if (!whole) {
    const folder = text.endsWith("/") ? target : path.dirname(target);
    return { files: isFolder(folder) ? listed(folder) : [] };
  }
  const bare = path.resolve(path.dirname(file), text.replace(/[?#].*$/, ""));
  const files = [target, bare].map(resolved).find((hits) => hits.length > 0);
  return files ? { files } : { missing: isFolder(bare) ? path.join(bare, "index") : bare };
}

async function main() {
  const queue = [...listed(app).filter((file) => !outside(file)), ...configs];
  const seen = new Set();
  const say = (kind, file) => process.stdout.write(`${kind}\t${file}\n`);
  while (queue.length > 0) {
    const file = queue.pop();
    if (![SCRIPT, STYLE, PRETTIER].some((kind) => kind.test(file)) || file.includes("/node_modules/") || !isFile(file)) continue;
    const real = fs.realpathSync(file);
    if (seen.has(real)) continue;
    seen.add(real);
    const text = fs.readFileSync(real, "utf8");
    if (!mayLeave(real, text)) continue;
    try {
      for (const one of await specifiers(real, text)) {
        const { files = [], missing } = reached(real, one);
        if (missing && outside(missing)) say("missing", missing);
        for (const hit of files.filter((file) => outside(file) && !foreign(file))) {
          say("path", hit);
          if (!one.scanned) queue.push(hit);
        }
      }
    } catch {
      say("unresolved", path.relative(app, real));
    }
  }
}

main();
JS
}
