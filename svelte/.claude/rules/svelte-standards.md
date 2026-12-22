---
paths:
  - "**/*.svelte"
  - "**/{svelte,vite,vitest,eslint,prettier}.config.*"
  - "**/{package,tsconfig}.json"
---
# Svelte Standards

A Svelte app passes Prettier, ESLint, `svelte-check` and Vitest at 100%
functions, lines, branches and statements, with no warning printed.

## The Rule

- Prettier loads `prettier-plugin-svelte`. ESLint holds every component to
  `@eslint/js` and `eslint-plugin-svelte` recommended rules, and one with
  `lang="ts"` to `typescript-eslint` too.
- In `eslint.config.js`, list under `languageOptions.globals` each type
  `no-undef` flags, as `RequestInfo: "readonly"`.
- Keep any `tsconfig.json` `strict` with every check on.
- Keep `npm audit` clean; lift a vulnerable transitive package through
  `overrides`, a pin as `dependency-pins.md` states.
<!-- audited: 4faf64193c58 -->
