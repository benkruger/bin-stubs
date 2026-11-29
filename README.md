# bin-stubs

One `bin/` folder that gives every app in a repo the same gate: format, lint,
build and test at full coverage. A coding agent runs the same few scripts in
any repo, in any of seven languages, from its first edit to a landed commit.

## Install

Copy into the root of the target repo:

- `bin/`
- everything in `starter/`: `CLAUDE.md`, `.claude/`, `.githooks/` and `tests/`
- `<language>/.claude/rules/` for each language an app uses: `typescript`,
  `javascript`, `python`, `rails`, `rust`, `ios` or `shell`

Then run `bin/dependencies` and `bin/ci`.

An app is the repo root, or a top-level folder, holding a `package.json`,
`pyproject.toml`, `Gemfile`, `Cargo.toml`, `Package.swift`, an Xcode project
or an executable `test/run`. Each script runs the apps that own the paths it
is given, or the files changed since the last commit. `bin/ci` also runs the
repo suite, `tests/run`, which runs the guards in `tests/guards`, and every
check in `checks/`.

## The loop

1. `bin/start <branch>`, then `cd .worktrees/<branch>`. Make every edit and run
   every script there.
2. Edit, then run `bin/changed`. It formats, lints and tests the files changed
   since the last commit and holds each changed source to 100% coverage. To
   run one test file: `bin/test <file>`.
3. Write the commit message to a file from `mktemp /tmp/flow-commit-msg.XXXXXX`
   and run `bin/commit <branch> <msgfile>` (`--no-push` keeps it local). It
   reviews any edited rule with `claude -p`, runs `bin/ci`, then commits and
   pushes. It prints one JSON line: `{"status":"ok","sha":"…"}`, or
   `{"status":"error","step":"…","detail":"…"}` naming why it refused.
4. `bin/complete <branch> <msgfile>`, from the worktree, squashes the branch
   onto `main`, pushes it and deletes the worktree.

## Scripts

- `bin/ci` runs format check, lint, build and test for every app, the four
  steps at once, and prints PASS, FAIL or SKIP per app. One FAIL fails the
  gate.
- `bin/changed` formats, lints and tests what changed since the last commit;
  `--files` prints the list.
- `bin/format` rewrites unformatted code; `--check` reports it and rewrites
  nothing.
- `bin/lint` runs every linter with every rule on and fails on any warning.
- `bin/build` compiles and type-checks.
- `bin/test` runs the tests and fails any source below 100% coverage.
- `bin/dependencies` is the only script that installs or updates packages.
- `bin/open` starts a web app on 127.0.0.1; `bin/qa` runs its end-to-end tests
  outside `bin/ci`.
- `bin/scan` searches: `refs <string>`, `log <git-log-args>`, `grep <rg-args>`,
  `files <pathspec>`.
- `bin/query "<sql>"` runs a read-only database query.
- `bin/merge` squashes a branch onto `main` through `bin/commit`;
  `bin/cleanup` removes the branches, and their worktrees, whose work is in
  `main`.

## Arguments

- A path picks the app that owns it: `bin/test web/tests/a.test.ts`. `.` picks
  every app. A path that names nothing fails `bin/format`, `bin/lint` and
  `bin/build`.
- `--<app>` (its folder name, `_` written `-`), `--root` and `--suite` pick
  apps by name. `--all`, with no path, runs every app on all of its files.
- Options the app's own tools take pass through: `bin/test -k name`,
  `bin/test -p core`.
- `bin/ci --force` reruns an app whose last green run matches the tree;
  `--clean` clears those records; `--jobs N` caps how many apps run at once.

## Reading a failure

- SKIP means the app's files, configs and tools are the same as on its last
  green run.
- A failing step prints its tool's own output. Change the code it flags; each
  `.claude/rules/` file states what a check enforces.
- "run bin/dependencies": packages are missing or do not match the lockfile.
- A toolchain mismatch names the pinned version; install that version.
- An app slower than its recorded `.ci-timeout` fails; make it faster.

## What the agent never does

- `git commit`, `checkout`, `reset`, `restore`, `stash`, `clean`, `rebase` or a
  force push. `.claude/settings.json` and `.claude/hooks/require-bin` block
  them, and `.githooks/pre-commit` refuses any commit `bin/commit` did not
  make.
- Run a toolchain or package manager directly (`npm test`, `npm install`,
  `cargo`, `ruff`, `rubocop`, `swift` and so on). `require-bin` blocks it; the
  `bin/` script that wraps the tool is the way in.
- Edit `bin/`, `tests/guards`, `tests/run`, `tests/lib/`,
  `.claude/settings.json`, `.claude/hooks/` or `.githooks/` without the repo
  owner's go.

## Requirements

`git`, `bash`, `perl`, `jq`, `shellcheck`, `shfmt`, `markdownlint-cli2`,
`ripgrep` for `bin/scan`, the `claude` CLI for `bin/commit`, and each app's
toolchain: Node and npm
(TypeScript, JavaScript), uv (Python), Ruby and Bundler (Rails), Rust with
`cargo-llvm-cov` (Rust), Xcode (iOS).
