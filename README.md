# bin-stubs

bin-stubs is a `bin/` folder, and the rules, hooks and guards around it, that
make a repo ready for coding agents. Every app in the repo, in any of eight
languages (TypeScript, JavaScript, Svelte, Python, Rails, Rust, iOS and
shell), gets the same scripts and the same strict gate, so an agent has
exactly one way to format, lint, build, test and commit.

A Claude Code skill, `/prime`, sets it up in your repo. Nothing is copied by
hand.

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
root's Cargo workspace belongs to the root app. A root `package.json` or
`pyproject.toml` beside other apps is not an app when the root has no code of
its own in that language: it only holds settings.

Apps can share an npm or a uv workspace. `bin/dependencies` installs its
packages once, in the workspace's folder, and each app is still checked on its
own. A member with no `.nvmrc`, `packageManager` or `.python-version` of its
own uses the workspace's.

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
  - Biome and ESLint run every rule of their recommended sets,
    RuboCop with new cops enabled, and swift-format every rule.
  - Ruff, Clippy and ShellCheck run at their defaults or stricter.
  - The guards fail a config that turns a rule off and every suppression
    comment.
- **Warnings fail.** Compiler, linter and test-run warnings count as
  failures, so a warning fails the gate, all but Node's
  `ExperimentalWarning`, which no code can answer.
- **Small files.** No authored file passes 65,536 bytes. A file that would is
  split by responsibility, each part with its own twin test, so an agent can
  always read a whole file and its test.
- **No comments.** The code is its own account. Only lines a tool reads stay:
  a shebang, a Ruby magic comment, a shellcheck `source=` line, Swift's
  tools-version line, a Dockerfile's opening directives and an HTML
  placeholder such as `<!--app-html-->`. The guards fail the rest, or
  `bin/lint` where ESLint reads the file. They read Bash, CSS, SCSS, Less,
  Dockerfiles, `.env` files, HTML, INI, `setup.cfg`, JavaScript, TypeScript,
  Svelte, JSON, Makefiles, notebooks, Python, Ruby, Rust, Swift, `.xcconfig`,
  TOML and YAML. In INI, `setup.cfg` and a Makefile's recipes a `#` can be
  part of a value or a command, so only a line that is all comment counts.
  Elsewhere in a Makefile a comment at a line's end fails too, `target: ## help`
  included.
- **No new languages.** `.languages` lists each language the repo uses. The
  guards fail a program file in any other, and a program of another language
  pasted in a shell script. Adding one takes a plan you approved.
- **Every test runs.** The guards fail a test marked skipped, focused, todo
  or expected to fail. They also fail a setting that leaves tests out of the
  run and a time limit set on a whole suite, higher or lower, in a config or
  with a test command's `--timeout` or Mocha's `-t`; only one test may have
  its own, as a fixed number. `bin/test` asks Vitest, Mocha and Playwright
  themselves which settings they run with and which tests they leave out.
- **Pinned toolchains and packages.** Each app pins its toolchain:
  `.nvmrc`, `.python-version`, `.ruby-version`, `rust-toolchain.toml` or
  `.xcode-version`. An `.nvmrc` of `26` fits every Node 26. Only
  `bin/dependencies` installs packages, and every other script fails when
  they do not match the lockfile. A dependency held back or patched needs a
  check in `checks/` that fails on its revisit date, at most 30 days out.

### Fast, so there is never a reason to skip it

- `bin/ci` runs an app's four steps (format check, lint, build and test) at
  once. It runs up to `--jobs N` apps at once, by default half the CPUs,
  capped at 4, and the repo's suite beside them. `bin/format` rewrites
  files, so it runs its suite first.
- A shell app's twin tests start longest first, so short ones fill the end
  of the run. Each full run saves how long every twin took in the repo's
  `.git/test-times`.
- **Sentinels.** Each step that passes writes a sentinel: an empty file in
  the repo's `.git/ci-passes/`, named for the step and a hash of:
  - the files in the app's folder, as git sees them, new files included;
  - the files in each path the app's `.ci-inputs` lists;
  - the `bin/` scripts that check the app;
  - the lockfiles and toolchain pins in the folders above it, and the
    toolchain's version.

  `.ci-inputs` is a file in the app's folder with one path a line, such as
  `../shared` or `../.editorconfig`. An app that uses nothing outside its
  folder needs none. A change to anything it uses and does not list, or that
  git ignores, does not run it again.

  A root app leaves out `README.md`, `CLAUDE.md`, the pages in `.claude/` and
  `checks/`, and the nested app folders, except the ones it lists.

  The hash is made again when the steps end: if it changed while they ran, as
  when a file is edited, the run says so and writes no sentinel.

  A later run with the same hash skips the step and reports SKIP, on any
  branch and in any worktree, because they all share that one store.
  A sentinel no run has used for 30 days is deleted.
- `bin/start` links or clones main's installed packages into a new worktree,
  which skips on main's sentinels, so a fresh branch starts warm. It copies no
  `.env`, so an app whose steps load one has another hash there, and runs in
  full, until the main checkout's `.env` is copied in. A Python
  app that installs itself gets a `.venv` of its own there, from the lockfile
  and with no download, so its tests run the branch's code. It names the
  files git ignores that the worktree lacks, such as `.env`, and copies none.
- `bin/ci --changed` makes the same checks as `bin/ci`; only the file list
  differs: the files changed since the last commit, not every file.
- `.ci-timeout` records each app's full-run time per machine and per what ran
  with it: the other apps, the repo's suite, or nothing. A run more than 20%
  and 5 seconds over the time recorded for the same company fails, so the gate
  stays fast. Company with no time of its own is held to the lowest time
  recorded with all of it and more, if there is one. A faster run never lowers
  the recorded time. A Rust or iOS run that had to build its packages first, as
  in a new worktree or after an update, is not timed, and neither is an app
  when another one, or the suite, ran beside it without a full pass.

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
  report, an audit's files, and the folder `bin/scratch` makes for the
  agent's own temp files. `bin/start` wipes a new branch's folder,
  `bin/cleanup <branch>` deletes that branch's folder, and anything kept for
  7 days is deleted.
- SimpleCov's results and the TypeScript and Svelte builds' scratch config go
  there too, so a run writes nothing into the app.

### Guards and rules

- `tests/guards` runs inside `bin/ci` and checks what no single tool covers:
  file size, comments, suppressions, skipped tests, time limits set on
  a whole suite, lint configs that turn rules off, shell script standards,
  Markdown, and the format of the rules themselves.
- `.claude/rules/` holds one topic per file and no folders. A rule a check
  can test names the check; a rule on how to work names none. A rule about
  one kind of file opens with `paths:` and loads when such a file is
  touched; the rest load every session, within 8,000 characters for the
  rules every repo gets.
- `bin/commit` has a separate Claude session review every edited rule. The
  review never edits a rule: it stamps a clean one, or stops the commit and
  prints what is wrong and the limits, for the author to fix. A rule whose
  text the commit does not change is never reviewed. The guards fail a rule
  whose stamp no longer matches its text.

### What came from bin-stubs stays as shipped

- `tests/copy-list` names each file bin-stubs gave the repo, with its hash,
  and the bin-stubs commit it came from.
- The guards fail one that is changed, missing or no longer executable, and
  any other file in `bin/_<language>/`. The gate cannot be bent to fit one
  repo: a fix goes to bin-stubs, and every repo gets it.

### Staying on the path

- `.claude/hooks/require-bin` blocks direct toolchain and package-manager
  calls, the git commands that rewrite history, a `git merge` of any branch
  but `main`, and any command that names a path in `.git/ci-passes/` or in
  the scratchpad of Claude Code's session folder, which nothing here wipes.
  `.claude/settings.json` denies the commands that rewrite history too, and
  denies editing the gate, the sentinels and that scratchpad.
- `bin/commit` takes a message only in one shape: a short sentence for people,
  then `tl;dr`, why, and a line for each file. It refuses a co-author line, so
  git's own user is the only author, and `.claude/settings.json` stops Claude
  Code from adding one.
- `bin/commit` is the only way to commit. It reviews edited rules, runs
  `bin/ci` under a time limit, then commits and pushes. `.githooks/pre-commit`
  refuses any other commit; `bin/start` and `bin/commit` switch it on.
- Every step refuses to run while `main` holds uncommitted edits: changes are
  made on a branch from `bin/start`.
- Each branch is worked in its own worktree and lands on `main` as one
  squash.
- In a cloud session, `.claude/hooks/session-start` runs `bin/ci` at
  startup.

## Prime a repo

The `prime` skill reads the repo, reports what it will take, and does the
work with you. Start Claude Code in your repo with bin-stubs beside it:

```bash
git clone https://github.com/benkruger/bin-stubs.git
cd your-repo
claude --add-dir ../bin-stubs
```

Then type `/prime`. From a session in bin-stubs with the repo added, type
`/prime <path to the repo>`. The skill runs only when you type it.

Every mistake is caught at the earliest step that can catch it, and
bin-stubs's files land last: you learn everything the gate will fail before a
file of yours changes.

1. **Survey.** `bin/survey` lists the apps, the files in the way, and the
   hooks, CI and agent files. The agent reads the checks you run today.
   Changes nothing.
2. **Measure.** A throwaway clone gets the files and runs `bin/dependencies`
   and `bin/ci`, and every failure is counted. Changes nothing.
3. **Report.** One file holds the stops, what you gain and give up, the
   decisions that are yours and the order of work. Changes nothing.
4. **Close the distance.** Your code reaches the bar on `main`, the way you
   land a change today, one kind of fix at a time.
5. **Land.** One commit on `main` brings bin-stubs's files and the merged
   ones.
6. **Tune.** `bin/tune` finds this computer's fastest settings and writes
   `.ci-knobs`.
7. **Prove.** A fault planted in each app must fail `bin/ci --changed`, then
   goes.

It waits for your go three times: after the report, on each file of yours
that sits where one of bin-stubs's goes, and before landing, because landing
pushes `main`.

### When it stops

It names the gap and stops on:

- a branch other than `main`, or uncommitted changes;
- an app below a top-level folder;
- a language bin-stubs has no scripts for, or source code and no app;
- a `.gitignore` line that would keep one of bin-stubs's files out of git;
- a package manager or test tool the language's scripts do not use, such as
  pnpm, Bun, Poetry, or Jest in a TypeScript app. Move the app to the
  language's tools, or wait until bin-stubs learns yours.

It never changes one of bin-stubs's files to fit a repo, turns a check off,
adds an exemption or narrows coverage.

### What the repo holds after

- `bin/`: bin-stubs's scripts beside your own, with `bin/_<language>/` only
  for the languages you use.
- `tests/run`, `tests/guards`, `tests/lib/` and `tests/copy-list`.
- `.githooks/`, `.claude/hooks/`, and the `full-audit` and `tune-ci` skills.
- `.claude/rules/`: bin-stubs's rules and yours, side by side.
- `.claude/settings.json`, `.gitattributes` and `.gitignore`: yours, with
  bin-stubs's lines added.
- `CLAUDE.md`: yours alone.
- `.claude/not-a-bug.md`, when you settle that an audit's finding is not a
  bug: one line for each, yours alone, and no later audit reports it.
- `.ci-knobs` and `.ci-timeout`, which `bin/tune` and `bin/ci` write.

### What changes for the team

- Commits go only through `bin/commit`, and a branch lands on `main` as one
  squash.
- Code carries no comments, and every source meets the bar above.
- `bin/dependencies` moves every package to its newest version, past the
  range its manifest gives. Hold one back with a file in `checks/` that has a
  `pins=<name>` line. When the newest versions do not install together, it
  fails and leaves the manifest as it was.
- A check you run today that bin-stubs has no match for is marked `lost` in
  the report, so you decide before anything lands.

## Update a primed repo

Pull bin-stubs, then type `/prime` in the repo again. The steps are the same.
A file bin-stubs changed is replaced, a new one is added, and one it no
longer ships is deleted. Your own scripts, rules and settings stay.

## What bin-stubs checks today

- **TypeScript**: npm; Prettier; ESLint; strict `tsc`; Vitest, at 100%
  functions, lines, branches and statements.
- **JavaScript**: npm; Biome to format and lint; the app's own `build`
  script; `npm test` under c8, at 100% functions, lines, branches and
  statements.
- **Svelte**, for an app whose `package.json` lists `svelte`: npm; Prettier
  with its Svelte plugin; ESLint; the app's own `build` script;
  `svelte-check`, failing on a warning; Vitest, at 100% functions, lines,
  branches and statements of every component and script.
- **Python**: uv; Ruff to format and lint; `mypy --strict`; pytest, at 100%
  statements and branches.
- **Rails**: Bundler; RuboCop, Brakeman and bundler-audit; a Zeitwerk eager
  load; Minitest, at 100% lines and branches.
- **Rust**: Cargo; rustfmt; Clippy; `cargo build`; `cargo test`, at 100%
  lines.
- **iOS**: Swift packages; swift-format to format and lint; `xcodebuild` or
  `swift build`; the app's own tests, at 100% lines.
- **Shell**: shfmt; ShellCheck; a twin test for every script.

Not yet: other languages, SvelteKit, other package managers and test tools,
apps below a top-level folder, and a default branch other than `main`.

## Scripts

- `bin/ci` runs the four steps for every app and prints PASS, FAIL or SKIP
  per app. One FAIL fails the gate. Its one trip to the network is
  the check for unsafe packages: `npm audit`, `uv audit`, `bundler-audit` or
  `cargo audit`. It fails when that check cannot run.
- `bin/ci --changed` runs the four steps on what changed since the last commit;
  `--files` prints the list.
- `bin/format` rewrites unformatted code; `--check` reports it and rewrites
  nothing.
- `bin/lint` runs every linter and fails on any finding, warnings included.
- `bin/build` compiles and type-checks.
- `bin/test` runs the tests and fails any source below 100% coverage.
- `bin/dependencies` is the only script that installs or updates packages.
- `bin/open` starts a web app on 127.0.0.1 and opens its page in the browser:
  Rails, Vite, VitePress, Next.js, Astro, Nuxt, Gatsby, Angular, Vue CLI,
  webpack, Rspack, Rsbuild or Parcel. It refuses a dev server it does not
  know, or one the dev script does not end with, which could listen on every
  network, and a Rails or Next.js port already in use. `bin/qa` runs the
  app's end-to-end tests outside `bin/ci`.
- `bin/scan` searches: `refs <string>`, `log <git-log-args>`, `grep <rg-args>`,
  `files <pathspec>`. `grep` searches the repo, and reads piped text only when
  given `-` as its path.
- `bin/query "<sql>"` runs a read-only database query. It refuses a role that
  can change anything, and says what that role can change.
- `bin/scratch` makes a folder for temp files in the branch's own temp folder
  and prints its path; `bin/cleanup` deletes it with the branch.
- `bin/tune` times `bin/ci` at each setting on this computer and saves the
  fastest in `.ci-knobs`.
- `bin/merge` squashes a branch onto `main` through `bin/commit`;
  `bin/cleanup <branch>` removes that branch and its worktree once its work
  is in `main`, and touches no other; `bin/complete` runs both.

Two more stay in bin-stubs and give the `prime` skill its facts. Neither
changes a file:

- `bin/survey <repo>` prints what a repo is and what is in the way. A line
  that starts with `stop` is one bin-stubs has no answer for.
- `bin/copy-list [language...]` prints every file a repo gets.

## Arguments

- A path picks the app that owns it: `bin/test web/tests/a.test.ts`. `.` picks
  every app. A path that names nothing fails `bin/format`, `bin/lint` and
  `bin/build`.
- `--<app>` (its folder name, `_` written `-`) picks an app by name. `--all`,
  with no path, runs every app on all of its files.
- Options the app's own tools take pass through: `bin/test -k name`,
  `bin/test -p core`. Everything after `--` goes to the test tool, even a word
  that names an app: `bin/test api -- web`.
- `bin/test` refuses an option that leaves tests out, such as `--skip`,
  `--exclude` or `-k "not slow"`. Name the test to run instead.
- `--jobs N` caps how many apps run at once.

## Reading a failure

- On a terminal, `bin/ci` keeps one line of how many apps are done while it
  runs.
- SKIP means everything the app's steps read is the same as on its last green
  run.
- A failing step prints its tool's own output. Change the code it flags; each
  `.claude/rules/` file states what a check enforces.
- "run bin/dependencies": packages are missing or do not match the lockfile.
- A toolchain mismatch names the pinned version; install that version.
- "prime this repo again": a file from bin-stubs was changed or lost, or an
  app uses a language the repo has no scripts for yet. Type `/prime`.
- An app slower than its recorded `.ci-timeout` fails; make it faster.

## What the agent never does

- `git commit`, `checkout`, `reset`, `restore`, `stash`, `clean`, `rebase` or a
  force push.
- Run a toolchain or package manager directly (`npm test`, `npm install`,
  `cargo`, `ruff`, `rubocop`, `swift` and so on); the `bin/` script that wraps
  the tool is the way in.
- Rewrite a file with `sed -i`, `perl -i`, `ruby -i` or `awk -i inplace`;
  the hook refuses those flags and points to the Edit tool.
- Run `bin/ci --force`; the hook refuses it, and `bin/commit` runs `bin/ci`.
- Edit `bin/`, `tests/guards`, `tests/run`, `tests/lib/`,
  `.claude/settings.json`, `.claude/hooks/` or `.githooks/` without the repo
  owner's go.

## Requirements

- `git`, `bash`, `perl`, `jq`, `shellcheck`, `shfmt` and `markdownlint-cli2`;
  `python3` when the repo holds Python files and `ruby` when it holds Ruby
  files, which the guards parse; `ripgrep` for `bin/scan`; and the `claude`
  CLI for `bin/commit`.
- Each app's toolchain: Node and npm (TypeScript, JavaScript, Svelte),
  uv (Python), Ruby and Bundler (Rails), Rust with `cargo-llvm-cov` and
  `cargo-audit` (Rust), Xcode (iOS).
