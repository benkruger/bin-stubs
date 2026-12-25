#!/usr/bin/env bash

seed_svelte() {
  local app="$1"
  mkdir -p "$app"
  hold_typescript "$app"
  node --version | sed 's/^v//' >"$app/.nvmrc"
  mkdir -p "$app/src" "$app/tests"
  cat >"$app/package.json" <<'EOF'
{
  "name": "app",
  "private": true,
  "type": "module",
  "devDependencies": {
    "@eslint/js": "latest",
    "@eslint/json": "latest",
    "@sveltejs/vite-plugin-svelte": "latest",
    "@testing-library/svelte": "latest",
    "@vitest/coverage-v8": "latest",
    "eslint": "latest",
    "eslint-plugin-svelte": "latest",
    "globals": "latest",
    "jsdom": "latest",
    "prettier": "latest",
    "prettier-plugin-svelte": "latest",
    "svelte": "latest",
    "svelte-check": "latest",
    "typescript": "~6.0.0",
    "typescript-eslint": "latest",
    "vite": "latest",
    "vitest": "latest"
  }
}
EOF
  (cd "$app" && npm pkg set "packageManager=npm@$(npm --version)")
  printf '%s\n' '{' '  "plugins": ["prettier-plugin-svelte"]' '}' >"$app/.prettierrc.json"
  cat >"$app/eslint.config.js" <<'EOF'
import js from "@eslint/js";
import json from "@eslint/json";
import svelte from "eslint-plugin-svelte";
import { defineConfig } from "eslint/config";
import globals from "globals";

export default defineConfig([
  {
    files: ["**/*.js", "**/*.svelte"],
    extends: [js.configs.recommended, svelte.configs.recommended],
    languageOptions: { globals: globals.browser },
  },
  {
    files: ["**/*.json"],
    plugins: { json },
    language: "json/json",
    extends: ["json/recommended"],
  },
]);
EOF
  cat >"$app/vitest.config.js" <<'EOF'
import { svelte } from "@sveltejs/vite-plugin-svelte";
import { svelteTesting } from "@testing-library/svelte/vite";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [svelte(), svelteTesting()],
  test: { environment: "jsdom" },
});
EOF
  printf '# App\n' >"$app/README.md"
  cat >"$app/src/Add.svelte" <<'EOF'
<script>
  let { a, b } = $props();
  const sum = $derived(a+b);
</script>

<p>{sum}</p>
EOF
  cat >"$app/tests/Add.test.js" <<'EOF'
import { render, screen } from "@testing-library/svelte";
import { expect, test } from "vitest";
import Add from "../src/Add.svelte";

test("add", () => {
  render(Add, { a: 1, b: 2 });
  expect(screen.getByText("3")).toBeTruthy();
});
EOF
}

stub_svelte() {
  mkdir -p "$1/node_modules/svelte"
  printf '{ "dependencies": { "svelte": "5.0.0" } }\n' >"$1/package.json"
  printf '{ "name": "svelte", "version": "5.0.0" }\n' >"$1/node_modules/svelte/package.json"
}

svelte_typescript() {
  local app="$1"
  cat >"$app/tsconfig.json" <<'EOF'
{
  "compilerOptions": {
    "strict": true,
    "noEmit": true,
    "module": "esnext",
    "moduleResolution": "bundler",
    "target": "esnext",
    "skipLibCheck": true,
    "allowJs": true,
    "types": ["vite/client"]
  }
}
EOF
  cat >"$app/eslint.config.js" <<'EOF'
import js from "@eslint/js";
import json from "@eslint/json";
import svelte from "eslint-plugin-svelte";
import { defineConfig } from "eslint/config";
import globals from "globals";
import tseslint from "typescript-eslint";

export default defineConfig([
  {
    files: ["**/*.js", "**/*.ts", "**/*.svelte"],
    extends: [
      js.configs.recommended,
      tseslint.configs.recommended,
      svelte.configs.recommended,
    ],
    languageOptions: { globals: globals.browser },
  },
  {
    files: ["**/*.svelte"],
    languageOptions: { parserOptions: { parser: tseslint.parser } },
  },
  {
    files: ["**/*.json"],
    plugins: { json },
    language: "json/json",
    extends: ["json/recommended"],
  },
]);
EOF
  cat >"$app/src/Add.svelte" <<'EOF'
<script lang="ts">
  let { a, b }: { a: number; b: number } = $props();
  const sum = $derived(a + b);
</script>

<p>{sum}</p>
EOF
}

idle_test() {
  printf '%s\n' 'import { expect, test } from "vitest";' '' "test(\"$1\", () => {" "  expect(1).toBe($2);" '});'
}
