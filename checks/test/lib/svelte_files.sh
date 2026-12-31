#!/usr/bin/env bash

component_test() {
  local name="$1" from="$2" props="$3" text="$4"
  printf '%s\n' 'import { render, screen } from "@testing-library/svelte";' 'import { expect, test } from "vitest";' \
    "import $name from \"$from\";" '' "test(\"$name\", () => {" "  render($name$props);" \
    "  expect(screen.getByText(\"$text\")).toBeTruthy();" '});'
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
  perl -0pi -e 's/from "globals";\n/$&import tseslint from "typescript-eslint";\n/; s/"\*\*\/\*\.js", /$&"**\/*.ts", /;
    s/\[(js\S+) (svelte\S+)\],/[\n      $1\n      tseslint.configs.recommended,\n      $2,\n    ],/;
    s/  \{\n    files: \["\*\*\/\*\.json"/  {\n    files: ["**\/*.svelte"],\n    languageOptions: { parserOptions: { parser: tseslint.parser } },\n  },\n$&/' \
    "$app/eslint.config.js"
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
