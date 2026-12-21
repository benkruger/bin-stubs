# bin-stubs

bin-stubs is a `bin/` folder, and the rules, hooks and guards around it, that
you copy into a repo to make it ready for coding agents. Every app in the
repo, in any of seven languages (TypeScript, JavaScript, Python, Rails, Rust,
iOS and shell), gets the same scripts and the same strict gate, so an agent
has exactly one way to format, lint, build, test and commit.

## Why

Left alone, a coding agent improvises differently in every repo. It calls
tools however it likes, skips or silences whatever fails, lets coverage
slide, leaves dead code and comments behind, and commits around the gate. The
result is AI slop, and it differs from repo to repo.

bin-stubs stops that in two ways:

- **It prepares the repo for agentic development.** Every source has one
  predictable test, every file is small enough to read whole, and every
  standard is written down as a rule the agent loads. An agent always knows
  where a thing goes and what good looks like.
- **It eliminates slop.** The gate fails anything short of the bar, the
  guards fail the usual escape hatches, and hooks keep the agent on the
  `bin/` path. Passing means the code is right, not that a check was
  dodged.

It is built to run unchanged in hundreds to thousands of repos. A check that
fails clean code is therefore treated as a worse bug than one that misses a
rare violation.

## How it works

### One set of scripts for every app

An app is the repo root, or a top-level folder, holding a `package.json`,
`pyproject.toml`, `Gemfile`, `Cargo.toml`, `Package.swift`, an Xcode project
or workspace, or an executable `test/run`. A folder that is a member of the
root's Cargo workspace belongs to the root app.

Each root script, such as `bin/test`, hands its work to `bin/_dispatch`. The
dispatcher finds the apps that own the paths it is given, or the files
changed since the last commit. It then runs the language's own script, such
as `bin/_python/test`, in each of those apps, several apps at once.

### The bar

- **Coverage only goes up.** `bin/ci --changed` holds every source it touches to
  100% coverage, and `bin/ci` holds every source there. Untested code, dead
  code included, cannot pile up.
- **Mirrored tests.** Every source has one twin test at a path its language
  fixes. `bin/ci --changed` fails a changed source with no twin. For example:
  - `src/a/b.ts` has `tests/a/b.test.ts`;
  - `pkg/b.py` has `tests/pkg/test_b.py`;
  - `app/models/b.rb` has `test/models/b_test.rb`;
  - the shell script `bin/x` has `test/bin/x_test.sh`.

  Rust and iOS apps run their whole suite instead.
- **Every lint rule stays on.** A lint rule turned off is an exit an agent
  will take, so a finding is fixed in the code, never silenced. The one
  exception is a rule only a comment could satisfy, such as RuboCop's
  `Style/Documentation`, since code carries no comments.
  - Biome runs its `all` preset, ESLint every rule of its recommended sets,
    RuboCop with new cops enabled, and swift-format every rule.
  - Ruff, Clippy and ShellCheck run at their defaults or stricter.
  - The guards fail a config that turns a rule off and every suppression
    comment.
- **Warnings fail.** Compiler, linter and test-run warnings count as
  failures, so a warning fails the gate.
- **Small files.** No authored file passes 65,536 bytes. A file that would is
  split by responsibility, each part with its own twin test, so an agent can
  always read a whole file and its test.
- **No comments.** The code is its own account. Only lines a tool reads stay:
  a shebang, a Ruby magic comment, a shellcheck `source=` line and Swift's
  tools-version line.
- **Every test runs.** The guards fail a test marked skipped, focused, todo
  or expected to fail. They also fail a setting that leaves tests out of the
  run, and a raised time limit.
- **Pinned toolchains and packages.** Each app pins its toolchain:
  `.nvmrc`, `.python-version`, `.ruby-version`, `rust-toolchain.toml` or
  `.xcode-version`. Only `bin/dependencies` installs packages, and every other
  script fails when they do not match the lockfile. A dependency held back
  or patched needs a check in `checks/` that fails on its revisit date, at
  most 30 days out.

### Fast, so there is never a reason to skip it

- `bin/ci` runs an app's four steps (format check, lint, build and test) at
  once. It runs up to `--jobs N` apps at once, by default half the CPUs,
  capped at 4, and the repo's suite beside them. `bin/format` rewrites
  files, so it runs its suite first.
- A shell app's twin tests start longest first, so short ones fill the end
  of the run. Each full run saves how long every twin took in the repo's
  `.git/test-times`.
- **Sentinels.** Each step that passes writes a sentinel: an empty file in
  the repo's `.git/ci-passes/`, named for the step and a hash of everything
  the step reads:
  - the app's files, its configs and its tool versions;
  - the files outside the app that its tools say it reads, such as path
    dependencies, lockfiles and `tsc`'s file list.

  A later run with the same hash skips the step and reports SKIP, on any
  branch and in any worktree, because they all share that one store.
  `--force` reruns it, and `--clean` deletes every sentinel; one no run has
  used for 30 days is deleted too. When a tool cannot say what it reads, the
  hash never matches, so `bin/ci` never skips on a guess.
- `bin/start` links or clones main's installed packages into a new worktree,
  which skips on main's sentinels, so a fresh branch starts warm.
- `bin/ci --changed` works only on the files changed since the last commit.
- `.ci-timeout` records each app's full-run time per machine and load. A run
  more than 20% and 5 seconds slower fails, so the gate stays fast.

### Tuned to the computer it runs on

- Six settings say how many things run at once: `apps`, a shell app's test
  `files`, the four `steps`, the `batches` a script hands its tool, the
  `tools` one step starts, and the `tests` in one test file. Each has a
  formula on the CPU count, so a computer nobody tuned still runs.
- `bin/tune` finds the fastest values for one computer. It copies the repo
  to a temp folder with no sentinels, runs the whole `bin/ci` there at each
  setting, prints every time, and writes that computer's line in
  `.ci-knobs`, as in `200854e0c7cd files=27 steps=4`. Commit the file.
- A setting comes from `BIN_KNOB_<NAME>` in the environment first, then the
  computer's line, then the formula. Another computer's line is ignored.
- Run `bin/tune` on a new repo, on a computer with no line, and when
  `bin/ci` has slowed. The `tune-ci` skill walks the agent through it.

### Temp files in one place

- Every script takes its temp files from `bin/lib/tmp.sh`, which keeps them
  in one folder per branch: `/tmp/<repo>-<id>/<branch>`, with `main` for the
  repo root.
- The command you run makes one folder there for its run and points `TMPDIR`
  at it, so its tools write there too. It deletes the folder when it ends. A
  run cut short stops what it started, waits for it, then deletes.
- A run that was killed leaves its folder; the next run on that branch
  deletes it.
- What should outlive a run goes in `kept/` there: a failed `bin/qa`'s
  report and a refused rule review's log. `bin/start` wipes a new branch's
  folder, `bin/cleanup` deletes the folder of every branch that is gone, and
  anything kept for 7 days is deleted.
- SimpleCov's results and the TypeScript build's scratch config go there
  too, so a run writes nothing into the app.

### Guards and rules

- `tests/guards` runs inside `bin/ci` and checks what no single tool covers:
  file size, comments, suppressions, skipped tests, raised time limits, lint
  configs that turn rules off, shell script standards, Markdown, and the
  format of the rules themselves.
- `.claude/rules/` holds one topic per file and no folders. A rule a check
  can test names the check; a rule on how to work names none. A rule about
  one kind of file opens with `paths:` and loads when such a file is
  touched; the rest load every session, within 8,000 characters for the
  rules every repo gets.
- `bin/commit` has a separate Claude session review every edited rule and
  stamp it, and prints what that review cut and why. The guards fail a rule
  whose stamp no longer matches its text.

### Staying on the path

- `.claude/hooks/require-bin` blocks direct toolchain and package-manager
  calls, the git commands that rewrite history, and any command that names a
  path in `.git/ci-passes/`. `.claude/settings.json` denies those git
  commands too, and denies editing the gate and the sentinels.
- `bin/commit` is the only way to commit. It reviews edited rules, runs
  `bin/ci` under a time limit, then commits and pushes. `.githooks/pre-commit`
  refuses any other commit; `bin/start` and `bin/commit` switch it on.
- Each branch is worked in its own worktree and lands on `main` as one
  squash.
- In a cloud session, `.claude/hooks/session-start` runs `bin/ci` at
  startup.

## Install

Copy into the root of the target repo:

- `bin/`, `tests/`, `.githooks/`, `.claude/hooks/` and `.claude/skills/`;
- the rules in `.claude/rules/`, less the `bin-stubs-*.md` files, which
  only this repo follows;
- for each language an app uses, the files in `<language>/.claude/rules/`,
  into the repo's `.claude/rules/`.

Then give the repo three files of its own:

- `.claude/settings.json`: this repo's, plus a deny on editing `bin/**`,
  `tests/guards`, `tests/lib/**`, `tests/run`, `.claude/hooks/**`,
  `.githooks/**`, `.claude/settings.json` and `.claude/settings.local.json`,
  each as `Edit(/<path>)` and `Edit(/.worktrees/*/<path>)`;
- `.gitattributes`: those paths, less the two settings files, marked
  `linguist-vendored`, so a root shell app needs no twin tests for them;
- `CLAUDE.md`: one H1 and what is true of that repo alone.

Merge into a file the repo already has rather than replacing it. The guards
fail a settings file whose hooks do not run `.claude/hooks/require-bin`, and
a `CLAUDE.md` over 400 lines or 12,000 characters. Then run
`bin/dependencies` and `bin/ci`.

## Scripts

- `bin/ci` runs the four steps for every app and prints PASS, FAIL or SKIP
  per app. One FAIL fails the gate.
- `bin/ci --changed` runs the four steps on what changed since the last commit;
  `--files` prints the list.
- `bin/format` rewrites unformatted code; `--check` reports it and rewrites
  nothing.
- `bin/lint` runs every linter and fails on any finding, warnings included.
- `bin/build` compiles and type-checks.
- `bin/test` runs the tests and fails any source below 100% coverage.
- `bin/dependencies` is the only script that installs or updates packages.
- `bin/open` starts a web app on 127.0.0.1; `bin/qa` runs its end-to-end tests
  outside `bin/ci`.
- `bin/scan` searches: `refs <string>`, `log <git-log-args>`, `grep <rg-args>`,
  `files <pathspec>`.
- `bin/query "<sql>"` runs a read-only database query.
- `bin/tune` times `bin/ci` at each setting on this computer and saves the
  fastest in `.ci-knobs`.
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
- `bin/ci --force` reruns a step that has a sentinel; `--clean` deletes every
  sentinel; `--jobs N` caps how many apps run at once.

## Reading a failure

- On a terminal, `bin/ci` keeps one line of how many apps are done while it
  runs.
- SKIP means everything the app's steps read is the same as on its last green
  run.
- A failing step prints its tool's own output. Change the code it flags; each
  `.claude/rules/` file states what a check enforces.
- "run bin/dependencies": packages are missing or do not match the lockfile.
- A toolchain mismatch names the pinned version; install that version.
- An app slower than its recorded `.ci-timeout` fails; make it faster.

## What the agent never does

- `git commit`, `checkout`, `reset`, `restore`, `stash`, `clean`, `rebase` or a
  force push.
- Run a toolchain or package manager directly (`npm test`, `npm install`,
  `cargo`, `ruff`, `rubocop`, `swift` and so on); the `bin/` script that wraps
  the tool is the way in.
- Rewrite a file with `sed -i`, `perl -i`, `ruby -i` or `awk -i inplace`;
  the hook refuses those flags and points to the Edit tool.
- Run `bin/ci --force` or `bin/ci --clean`; the hook refuses both, and
  `bin/commit` runs `bin/ci`.
- Edit `bin/`, `tests/guards`, `tests/run`, `tests/lib/`,
  `.claude/settings.json`, `.claude/hooks/` or `.githooks/` without the repo
  owner's go.

## Requirements

- `git`, `bash`, `perl`, `jq`, `shellcheck`, `shfmt` and `markdownlint-cli2`;
  `python3` when the repo holds Python files and `ruby` when it holds Ruby
  files, which the guards parse; `ripgrep` for `bin/scan`; and the `claude`
  CLI for `bin/commit`.
- Each app's toolchain: Node and npm (TypeScript, JavaScript), uv (Python),
  Ruby and Bundler (Rails), Rust with `cargo-llvm-cov` (Rust), Xcode (iOS).
