#!/usr/bin/env bash

hold_typescript() {
  local top
  top="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null)" || return 0
  mkdir -p "$top/checks"
  cp "$BIN_STUBS/checks/typescript-6.0" "$top/checks/typescript-6.0"
}

seed_typescript() {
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
    "@vitest/coverage-v8": "latest",
    "eslint": "latest",
    "prettier": "latest",
    "typescript": "~6.0.0",
    "typescript-eslint": "latest",
    "vitest": "latest"
  }
}
EOF
  (cd "$app" && npm pkg set "packageManager=npm@$(npm --version)")
  cat >"$app/eslint.config.js" <<'EOF'
import js from "@eslint/js";
import json from "@eslint/json";
import { defineConfig } from "eslint/config";
import tseslint from "typescript-eslint";

export default defineConfig([
  {
    files: ["**/*.ts", "**/*.tsx"],
    extends: [js.configs.recommended, tseslint.configs.recommended],
  },
  {
    files: ["**/*.js"],
    extends: [js.configs.recommended],
  },
  {
    files: ["**/*.json"],
    plugins: { json },
    language: "json/json",
    extends: ["json/recommended"],
  },
]);
EOF
  cat >"$app/tsconfig.json" <<'EOF'
{
  "compilerOptions": {
    "strict": true,
    "noEmit": true,
    "module": "esnext",
    "moduleResolution": "bundler",
    "target": "esnext",
    "skipLibCheck": true,
    "jsx": "react-jsx",
    "types": []
  }
}
EOF
  printf '# App\n' >"$app/README.md"
  cat >"$app/src/add.ts" <<'EOF'
export function add(a: number, b: number): number {
return a+b
}
EOF
  cat >"$app/tests/add.test.ts" <<'EOF'
import { expect, test } from "vitest";
import { add } from "../src/add";

test("add", () => {
  expect(add(1, 2)).toBe(3);
});
EOF
}

seed_javascript() {
  local app="$1"
  mkdir -p "$app"
  node --version | sed 's/^v//' >"$app/.nvmrc"
  mkdir -p "$app/src" "$app/tests"
  cat >"$app/package.json" <<'EOF'
{
  "name": "app",
  "private": true,
  "type": "module",
  "scripts": {
    "test": "node --test"
  },
  "devDependencies": {
    "@biomejs/biome": "latest",
    "c8": "latest"
  },
  "overrides": {
    "glob": "latest",
    "minimatch": "latest"
  }
}
EOF
  (cd "$app" && npm pkg set "packageManager=npm@$(npm --version)")
  printf '%s\n' '{' '  "formatter": {' '    "indentStyle": "space"' '  }' '}' >"$app/biome.json"
  printf '# App\n' >"$app/README.md"
  cat >"$app/src/index.js" <<'EOF'
export function add(a, b) {
return a+b
}
EOF
  cat >"$app/tests/index.test.js" <<'EOF'
import assert from "node:assert/strict";
import test from "node:test";
import { add } from "../src/index.js";

test("add", () => {
  assert.equal(add(1, 2), 3);
});
EOF
}
