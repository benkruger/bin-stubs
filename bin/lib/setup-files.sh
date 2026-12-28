#!/usr/bin/env bash

# shellcheck source=playwright.sh
. "${BASH_SOURCE[0]%/*}/playwright.sh"

runner_setup_files() {
  compgen -G './vite*.config.*' >/dev/null || return 0
  node --input-type=module -e '
    import { realpathSync, writeSync } from "node:fs";
    import { relative } from "node:path";
    process.env.TEST = "true";
    process.env.VITEST = "true";
    process.env.NODE_ENV ??= "test";
    const { createVitest } = await import("vitest/node");
    const vitest = await createVitest("test", { watch: false, run: true });
    const configs = [vitest.config, ...vitest.projects.map(({ config }) => config)];
    const files = new Set(configs.flatMap((config) => [config.setupFiles ?? [], config.globalSetup ?? []].flat()));
    for (const file of files) writeSync(3, relative(realpathSync("."), file) + "\n");
    await vitest.close();
    process.exit();
  ' 3>&1 >/dev/null 2>&1 || true
}
