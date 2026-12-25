#!/usr/bin/env bash

vitest_says() {
  compgen -G './vite*.config.*' >/dev/null || return 0
  node --input-type=module -e '
    import { realpathSync, writeSync } from "node:fs";
    import { relative } from "node:path";
    process.env.TEST = "true";
    process.env.VITEST = "true";
    process.env.NODE_ENV ??= "test";
    const { createVitest } = await import("vitest/node");
    const vitest = await createVitest("test", { watch: false, run: true });
    const say = (text) => writeSync(3, text + "\n");
    '"$1"'
    await vitest.close();
    process.exit();
  ' 3>&1 >/dev/null 2>&1 || true
}

vitest_setup_files() {
  vitest_says '
    const configs = [vitest.config, ...vitest.projects.map(({ config }) => config)];
    const files = new Set(configs.flatMap((config) => [config.setupFiles ?? [], config.globalSetup ?? []].flat()));
    for (const file of files) say(relative(realpathSync("."), file));
  '
}

vitest_coverage_include() {
  vitest_says '
    const globs = vitest.config.coverage.include ?? [];
    if (globs.some((glob) => glob !== "**")) say(globs.join(", "));
  '
}
