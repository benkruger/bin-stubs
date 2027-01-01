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

## Architecture

### Every app has its own scripts

```text
your-repo/
├── .apps          lists the apps:  .  web  ios  checks
├── bin/
│   ├── ci         reads .apps and runs each app's ci
│   └── _root/     the scripts of the app at the repo's top
├── web/bin/       ci format lint build test ...
├── ios/bin/       the same names
└── checks/bin/    the guards, and the lint of bash and Markdown
```

`.apps` lists the repo's apps, one folder to a line. `.` is an app at the
repo's top. An app's scripts are in its own `bin/`, and those of `.` are in
`bin/_root/`.

`bin/ci` runs each app's own `ci`, such as `web/bin/ci`, with the flags you
typed, several apps at once. Each app's `ci` runs that app's `format`, `lint`,
`build` and `test`. `bin/ci` knows nothing about languages.

`checks` is an app too. It holds the repo's own checks: the guards, the lint
of its bash and Markdown, and the checks that dependency pins need. It reads
the whole repo, so any edit runs it again.

The commands you and the agent work with, such as `start` and `commit`, are
about how you work and not about one repo, so no repo holds them. They are the
`local` app of bin-stubs. Install them once on each computer:

```bash
local/bin/install
```

It copies them to `~/.local/bin` and what they share to `~/.local/lib`. Each
one works on the repo you are in. Run it again when bin-stubs changes them.

An app whose steps all passed is skipped until its files change. A sentinel
records that, as [below](#fast-so-there-is-never-a-reason-to-skip-it).

### Duplicated on purpose

An app stands alone. It has its own lockfile, toolchain pin and scripts, the
tests of its scripts, and uses nothing outside its folder.

- **Why:** nothing outside an app's folder can break it, and an app can be
  read, moved or deleted alone.
- **The cost:** a fix to code three apps have is made three times.

Each app's `bin/lib/` also holds `app.sh` and `gate.sh`. They read the flags,
find the changed files, keep the sentinel, run the steps and handle temp files.
Every app uses these two, so in bin-stubs they live once, in `local/lib/`, and
the other apps have symlinks to them. The code that runs the script tests is
shared the same way, from `local/test/harness/`. Every other repo gets copies
of `app.sh` and `gate.sh`, locked, and none of the script tests.

A script's test sits in its app at the same path: `rails/test/bin/lint_test.sh`
tests `rails/bin/lint`.

For an audit or a review: the same code in two apps is not a finding. The
same code twice inside one app is.

### Who may change a script

- A script from bin-stubs changes only in bin-stubs. A repo's
  `.claude/settings.json` denies the edit, and the guards fail a changed copy.
- A script of the repo's own, such as `bin/migrate`, does one job. The agent
  shows it to you first, and the settings ask you before it is saved and
  before every later edit.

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
  its own, as a fixed number. A Playwright test always gets Playwright's 30
  seconds: no config, project or test may change it. `bin/test` asks Vitest
  and Mocha themselves which settings they run with and which tests they leave
  out.
- **Pinned toolchains and packages.** Each app pins its toolchain:
  `.nvmrc`, `.python-version`, `.ruby-version`, `rust-toolchain.toml` or
  `.xcode-version`. An `.nvmrc` of `26` fits every Node 26. Only
  `bin/dependencies` installs packages, and every other script fails when
  they do not match the lockfile. A dependency held back or patched needs a
  check in `checks/` that fails on its revisit date, at most 30 days out.

### Fast, so there is never a reason to skip it

- `bin/ci` runs an app's four steps (format check, lint, build and test) at
  once. It runs half as many apps at once as there are CPUs, capped at 4.
- **Sentinels.** When all of an app's steps pass, it writes a sentinel: an
  empty file in the repo's `.git/ci-passes/`, named for the app and a hash of
  the files in its folder, as git sees them, new files included, and its
  toolchain's version.

  The hash also covers the files the app's symlinks point to, so in bin-stubs an
  edit to `local/lib/gate.sh` runs every app. Any other change outside its
  folder does not run an app again. A root app leaves out `README.md`,
  `CLAUDE.md`, the pages in `.claude/` and the other apps' folders. The hash of
  `checks` covers the whole repo.

  The hash is made again when the steps end: if it changed while they ran, as
  when a file is edited, the run says so and writes no sentinel.

  A later run with the same hash skips the app and reports SKIP, on any
  branch and in any worktree, because they all share that one store.
  A sentinel no run has used for 30 days is deleted.
- `start` links or clones main's installed packages into a new worktree,
  which skips on main's sentinels, so a fresh branch starts warm. A Python
  app that installs itself gets a `.venv` of its own there, from the lockfile
  and with no download, so its tests run the branch's code. It names the
  files git ignores that the worktree lacks, such as `.env`, and copies none.
- `bin/ci --changed` makes the same checks as `bin/ci`; only the file list
  differs: the files changed since the last commit, not every file.
- `.ci-timeout` in each app records its slowest full run on each computer. A
  run more than 20% and 5 seconds over that fails, so the gate stays fast.
  Only a run in which every app ran in full is timed, and a Rust or iOS run
  that had to build its packages first is not.

### Tuned to the computer it runs on

- Two settings say how many things run at once: `apps`, and the test `files`
  of a shell app. Each has a formula on the CPU count, so a computer nobody
  tuned still runs.
- `tune` finds the fastest values for one computer in at most four runs. It
  copies the repo to a temp folder, builds every app once, then times the
  whole `bin/ci` there at the formulas, at half as many apps, at half as many
  again, and at half as many test files. It keeps the formulas unless another
  run is over 10% faster, and writes that computer's line in `.ci-knobs`, as
  in `200854e0c7cd apps=4 files=18`. Commit the file.
- A setting comes from `BIN_KNOB_<NAME>` in the environment first, then the
  computer's line, then the formula. Another computer's line is ignored.
- Run `tune` on a new repo, on a computer with no line, and when
  `bin/ci` has slowed. The `tune-ci` skill walks the agent through it.

### Temp files that clean up after themselves

- `bin/ci` and each app's scripts make one temp folder for a run, point
  `TMPDIR` at it so their tools write there too, and delete it when they end.
  A run cut short stops what it started, waits for it, then deletes.
- SimpleCov's results and the TypeScript and Svelte builds' scratch config go
  there too, so a run writes nothing into the app. A failed `bin/qa` keeps
  its report and prints where.
- The commands from `local` keep theirs in one folder per branch:
  `/tmp/<repo>-<id>/<branch>`, with `main` for the repo root. The
  next command on the branch deletes what a killed run left.
- What should outlive a run goes in `kept/` there: an audit's files, and the
  folder `scratch` makes for the agent's own temp files. `start` wipes a new
  branch's folder, `cleanup <branch>` deletes that branch's folder, and
  anything kept for 7 days is deleted.

### Guards and rules

- `checks/bin/guards` runs inside `bin/ci` and checks what no single tool
  covers: file size, comments, suppressions, skipped tests, time limits set on
  a whole suite, lint configs that turn rules off, shell script standards,
  and the format of the rules themselves.
- `.claude/rules/` holds one topic per file and no folders. A rule a check
  can test names the check; a rule on how to work names none. A rule about
  one kind of file opens with `paths:` and loads when such a file is
  touched; the rest load every session, within 8,000 characters for the
  rules every repo gets.
- `commit` has a separate Claude session review every edited rule. The
  review never edits a rule: it stamps a clean one, or stops the commit and
  prints what is wrong and the limits, for the author to fix. A rule whose
  text the commit does not change is never reviewed. The guards fail a rule
  whose stamp no longer matches its text.

### What came from bin-stubs stays as shipped

- `checks/copy-list` names each file bin-stubs gave the repo, with its hash,
  and the bin-stubs commit it came from.
- The guards fail one that is changed, missing or no longer executable. The
  gate cannot be bent to fit one repo: a fix goes to bin-stubs, and every
  repo gets it.

### Staying on the path

- `.claude/hooks/require-bin` lets the agent run only the scripts in the
  repo's own `bin/` folders, the commands from `local`, and programs such as
  `git` and `rg`. It blocks any other script, code typed into a command, such
  as `perl -e`, and direct toolchain and package-manager calls.
- It also blocks the git commands that rewrite history, a `git merge` of any
  branch but `main`, and any command that names a path in `.git/ci-passes/` or
  in the scratchpad of Claude Code's session folder, which nothing here wipes.
  `.claude/settings.json` denies the commands that rewrite history too, and
  denies editing the gate, the sentinels and that scratchpad.
- `commit` takes a message only in one shape: a short sentence for people,
  then `tl;dr`, why, and a line for each file. It refuses a co-author line, so
  git's own user is the only author, and `.claude/settings.json` stops Claude
  Code from adding one.
- `commit` is the agent's only way to commit. It reviews edited rules, runs
  `bin/ci` under a time limit, then commits and pushes. You can also commit by
  hand.
- Each branch is worked in its own worktree and lands on `main` as one
  squash.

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

1. **Survey.** The agent lists the apps, the files in the way, the hooks, CI
   and agent files, and the checks you run today. Changes nothing.
2. **Measure.** A throwaway clone gets the files and runs `bin/dependencies`
   and `bin/ci`, and every failure is counted. Changes nothing.
3. **Report.** One file holds the stops, what you gain and give up, the
   decisions that are yours and the order of work. Changes nothing.
4. **Close the distance.** Your code reaches the bar on `main`, the way you
   land a change today, one kind of fix at a time.
5. **Land.** One commit on `main` brings bin-stubs's files and the merged
   ones.
6. **Tune.** `tune` finds this computer's fastest settings and writes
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

- `.apps`, and `bin/`: bin-stubs's scripts beside your own.
- `<app>/bin/` in each app: the scripts of its language.
- `checks/bin/`: the guards and the lint of bash and Markdown.
- `checks/copy-list`: the files bin-stubs gave the repo.
- `.claude/hooks/`, and the `full-audit` and `tune-ci` skills.
- `.claude/rules/`: bin-stubs's rules and yours, side by side.
- `.claude/settings.json`, `.gitattributes` and `.gitignore`: yours, with
  bin-stubs's lines added.
- `CLAUDE.md`: yours alone.
- `.claude/not-a-bug.md`, when you settle that an audit's finding is not a
  bug: one line for each, yours alone, and no later audit reports it.
- `.ci-knobs` and `.ci-timeout`, which `tune` and `bin/ci` write.

### What changes for the team

- The agent commits only through `commit`, and a branch lands on `main` as
  one squash.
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
- `bin/ci --changed` runs the four steps on what changed since the last
  commit.
- `bin/dependencies` is the only script that installs or updates packages.
- `bin/open` starts a web app on 127.0.0.1 and opens its page in the browser:
  Rails, Vite, VitePress, Next.js, Astro, Nuxt, Gatsby, Angular, Vue CLI,
  webpack, Rspack, Rsbuild or Parcel. It refuses a dev server it does not
  know, or one the dev script does not end with, which could listen on every
  network, and a Rails or Next.js port already in use. `bin/qa` runs the
  app's end-to-end tests outside `bin/ci`.
- `bin/query "<sql>"` runs a read-only database query. It refuses a role that
  can change anything, and says what that role can change.

One more stays in bin-stubs and changes nothing: `bin/copy-list
[language...]` prints every file a repo gets.

## Commands

`local/bin/install` puts these on your PATH, and each works on the repo you are
in.

- `start <branch>` opens a worktree for a new branch in `.worktrees/`.
- `commit [--no-push] <branch>` runs `bin/ci` and commits, the message on its
  standard input.
- `finish <branch>` lands a branch and removes it. It runs `merge`, which
  squashes the branch onto `main` through `commit`, then `cleanup`, which
  removes the branch and its worktree once its work is in `main`, and touches
  no other.
- `scan` searches: `refs <string>`, `log <git-log-args>`, `grep <rg-args>`,
  `files <pathspec>`. `grep` searches the repo, and reads piped text only when
  given `-` as its path.
- `scratch` makes a folder for temp files in the branch's own temp folder and
  prints its path; `cleanup` deletes it with the branch.
- `tune` times `bin/ci` at each setting on this computer and saves the fastest
  in `.ci-knobs`.
- `stamp-rules` is for `commit` alone, which marks each rule it reviewed.

## Flags

| Flag | What it does |
| --- | --- |
| *(none)* | Runs format, lint, build and test |
| `--format` | Checks formatting |
| `--lint` | Runs every linter and fails on any finding |
| `--build` | Compiles and type-checks |
| `--test` | Runs the tests and fails a source below 100% coverage |
| `--changed` | Checks only the files changed since the last commit |
| `--force` | Ignores the sentinels and runs it all again |
| `--fix` | With `--format`, rewrites the files |
| `--help` | Prints every flag, with an example |

- Naming an app or a file runs only that: `bin/ci --test web` or
  `bin/ci --test web/tests/a.test.ts`. A name that is neither fails.
- A Rust or iOS app runs its whole suite when you name one of its files.

## Reading a failure

- On a terminal, `bin/ci` shows a row for each app while it runs: each step
  with ✓ or ✗ as it ends, the check for unsafe packages as `audit`, and the
  app's result once it is done.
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
- Run `bin/ci --force`; the hook refuses it, and `commit` runs `bin/ci`.
- Run a script outside the repo's `bin/` folders but the installed commands, or
  code typed into a
  command, such as `perl -e` or `python3 -c`.
- Edit `bin/`, an app's `bin/`, `checks/bin/`, `.claude/settings.json` or
  `.claude/hooks/` without the repo owner's go.

## Requirements

- `git`, `bash`, `perl`, `jq`, `shellcheck`, `shfmt` and `markdownlint-cli2`;
  `python3` when the repo holds Python files and `ruby` when it holds Ruby
  files, which the guards parse; `ripgrep` for `scan`; and the `claude` CLI
  for `commit`.
- The commands, from `local/bin/install`.
- Each app's toolchain: Node and npm (TypeScript, JavaScript, Svelte),
  uv (Python), Ruby and Bundler (Rails), Rust with `cargo-llvm-cov` and
  `cargo-audit` (Rust), Xcode (iOS).
