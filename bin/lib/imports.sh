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

const top = fs.realpathSync(spawnSync("git", ["rev-parse", "--show-toplevel"]).stdout.toString().trim());
const others = (process.env.OTHER_CHECKOUTS ?? "").split("\n").filter(Boolean);
const foreign = (file) => {
  const [owner] = [top, ...others].filter((checkout) => within(file, checkout)).sort((a, b) => b.length - a.length);
  return owner !== top;
};

function stat(file) {
  return foreign(path.resolve(file)) ? undefined : fs.statSync(file, { throwIfNoEntry: false });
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
  const { stdout } = spawnSync("git", args, { maxBuffer: 2 ** 30, stdio: ["ignore", "pipe", "ignore"] });
  return stdout.toString().split("\0").filter(Boolean).map((name) => path.resolve(folder, name));
}

let tracked;
function isTracked(file) {
  tracked ??= new Set(listed(top));
  return tracked.has(fs.realpathSync(file));
}

function mayLeave(file, text) {
  if (outside(file)) return STYLE.test(file) || /["']\.\.?(?:\/|["'])/.test(text);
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
  return node?.type === "Literal" && typeof node.value === "string" ? node.value : undefined;
}

function named(node) {
  switch (node.type) {
    case "ImportDeclaration":
    case "ExportNamedDeclaration":
    case "ExportAllDeclaration":
    case "ImportExpression":
      return spelled(node.source);
    case "TSImportType":
      return spelled(node.argument ?? node.source);
    case "CallExpression": {
      const { callee, arguments: [first] } = node;
      return callee.name === "require" || callee.object?.name === "require" ? spelled(first) : undefined;
    }
    default:
      return undefined;
  }
}

function quoted(text) {
  return [...text.matchAll(/(["'])(\.\.?\/(?:(?!\1)[^\n])*)\1/g)].map(([, , inside]) => ({ text: inside, guessed: true }));
}

function sharedConfig(file, text) {
  const spec = file.endsWith("package.json") ? /"prettier"\s*:\s*"([^"]+)"/ : /^\s*["']?([^\s"'{:]+)["']?\s*$/;
  const [, name] = text.match(spec) ?? [];
  return name ? [{ text: name }] : [];
}

function styleReads(file, text) {
  const bare = text.replace(/("[^"\n]*"|'[^'\n]*')|\/\*[\s\S]*?\*\//g, (_, string) => string ?? "");
  const loaded = /@(?:import|use|forward|plugin|config|reference)\s+(?:\([^)]*\)\s*)?(?:url\(\s*)?(["']?)([^"'()\s;]+)\1/g;
  const scanned = [/@source\s+(["']?)([^"'()\s;]+)\1/g, /\b(?:url|source)\(\s*(["']?)([^"'()\s]+)\1\s*\)/g];
  const beside = (name) => outside(file) && isFile(path.join(path.dirname(file), name));
  return [loaded, ...scanned].flatMap((rule) => [...bare.matchAll(rule)].map(([, , name]) => ({ name, scanned: rule !== loaded })))
    .filter(({ name }) => /^\.\.?(?:\/|$)/.test(name) || beside(name))
    .map((one) => ({ text: one.name.replace(/[^/]*[*?{[].*$/s, ""), scanned: one.scanned, style: true }));
}

async function specifiers(file, text) {
  if (STYLE.test(file)) return styleReads(file, text);
  if (PRETTIER.test(file)) return sharedConfig(file, text).filter((one) => /^\.\.?\//.test(one.text));
  const found = [];
  if (!PLAIN.test(file) && !file.endsWith(".svelte")) {
    const seen = installed("typescript")?.preProcessFile?.(text, true, true);
    for (const { fileName } of seen?.importedFiles ?? []) found.push({ text: fileName });
    for (const { fileName } of seen?.referencedFiles ?? []) found.push({ text: `./${fileName}` });
  }
  const styles = file.endsWith(".svelte") ? [...text.matchAll(/<style\b[^>]*>([\s\S]*?)<\/style>/g)] : [];
  for (const [, style] of styles) found.push(...styleReads(file, style));
  const tree = DECLARED.test(file) ? undefined : await treeOf(file, text).catch(() => undefined);
  if (!tree) found.push(...quoted(text));
  for (const node of tree ? nodes(tree) : []) {
    found.push({ text: named(node) }, { text: spelled(node), guessed: true, exact: true });
  }
  return found.filter((one) => /^\.\.?(?:\/|$)/.test(one.text));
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

function guessed(file, { text, exact }) {
  for (const target of [path.resolve(path.dirname(file), text), path.resolve(app, text)]) {
    if (!outside(target)) continue;
    if (CONFIG.test(file) && isFolder(target) && !within(app, target)) return { files: listed(target) };
    const files = (exact ? [target].filter(isFile) : resolved(target)).filter(isTracked);
    if (files.length > 0) return { files };
  }
  return {};
}

function styled(file, { text }) {
  const target = path.resolve(path.dirname(file), text);
  if (isFolder(target)) return { files: listed(target) };
  const names = [path.basename(target), `_${path.basename(target)}`];
  const tries = names.flatMap((name) => ["", ".css", ".scss", ".sass", ".less"].map((ending) => name + ending));
  const hit = tries.map((name) => path.join(path.dirname(target), name)).find(isFile);
  return hit ? { files: [hit] } : { missing: target };
}

function reached(file, one) {
  if (one.guessed) return guessed(file, one);
  if (one.style) return styled(file, one);
  const target = path.resolve(path.dirname(file), one.text);
  const bare = target.replace(/[?#].*$/, "");
  const files = [target, bare].map(resolved).find((hits) => hits.length > 0);
  return files ? { files } : { missing: bare };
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
    for (const one of await specifiers(real, text)) {
      const { files = [], missing } = reached(real, one);
      if (missing && outside(missing)) say("missing", missing);
      for (const hit of files.filter((file) => outside(file) && !foreign(file))) {
        say("path", hit);
        if (!one.scanned) queue.push(hit);
      }
    }
  }
}

main();
JS
}
