# bin-stubs

bin-stubs gives a repo one set of `bin/` scripts and one strict gate, so a
coding agent has one way to format, lint, build, test and commit.

## Why

Left alone, a coding agent works differently in every repo. It skips or
silences what fails, lets tests slide, leaves dead code behind and commits
around the checks.

With bin-stubs, one command says whether the code is good, and the usual ways
around it fail. A pass means the code is right, not that a check was dodged.

## What You Get

`bin/ci` passes only when:

- the tests cover all of the code, and each source has its own test;
- every linter passes, with nothing silenced;
- there are no warnings and no skipped tests;
- the code has no comments, so it has to be clear without them;
- no package has a known serious security hole.

Rust, iOS and shell [differ a little](#languages).

Every new branch also starts on the newest version of every package, except
one that the code cannot work with yet.

## Languages

| Language | Tools |
| --- | --- |
| TypeScript | npm, Prettier, ESLint, `tsc`, Vitest |
| JavaScript | npm, Biome, `npm test` under c8 |
| Svelte | npm, Prettier, ESLint, `svelte-check`, Vitest |
| Python | uv, Ruff, mypy, pytest |
| Rails | Bundler, RuboCop, Brakeman, Minitest |
| Rust | Cargo, rustfmt, Clippy, `cargo test` |
| iOS | Swift packages, swift-format, Xcode's tests or `swift test` |
| Shell | ShellCheck, shfmt |

Rust and iOS need full coverage, but not a test for each source. Shell needs a
test for each script, but its coverage is not measured. No tool finds security
holes in Swift packages.

Not supported yet: other languages, SvelteKit, other package managers and test
tools, an app deeper than a top-level folder, and a default branch other than
`main`.

## Install

1. Install `git`, `bash`, `perl`, `jq`, `ripgrep`, `shellcheck`, `shfmt`,
   `markdownlint-cli2` and the `claude` CLI.
2. Install the tools of each language you use: Node, uv, Ruby with Bundler,
   Rust or Xcode. Rust also needs `cargo-llvm-cov`, LLVM's tools and
   `cargo-audit`.
3. Clone bin-stubs and put its commands on your PATH:

   ```bash
   git clone https://github.com/benkruger/bin-stubs.git
   cd bin-stubs
   local/bin/install
   ```

To work on bin-stubs itself, install the tools of every language, and PPI for
Perl.

## Use

From the top of a repo that has these scripts:

```bash
start my-feature                               # a new worktree, on the newest packages
cd .worktrees/my-feature
bin/ci --changed                               # make your change, then check it
commit --no-push my-feature <~/message.txt     # check everything, then commit
cd ../..
finish my-feature <~/message.txt               # land on main, push, clean up
```

Commit as often as you like; `finish` lands them all as one commit, with its
own message. Write each message to a file first, in
[this shape](.claude/rules/commits.md).

| Command | What it does |
| --- | --- |
| `bin/ci` | Checks every app; `bin/ci --help` lists its flags |
| `bin/dependencies` | Moves every package to its newest version |
| `bin/open <app>` | Starts a web app and opens it in the browser |
| `bin/qa <app>` | Runs a web app's end-to-end tests |
| `bin/query "<sql>"` | Reads the database, and can change nothing |
| `bin/migrate <app>` | Applies the changes in `data/` to your database |

`bin/ci` prints one line for each app:

- **PASS**: everything is good.
- **FAIL**: what to fix is printed above.
- **SKIP**: nothing changed since it last passed.

## Rules

A repo also gets short rules for the coding agent: how to work with you, how
to write each language well and how to change the database.

A fresh reviewer checks each plan and each commit against these rules, and a
broken rule stops it.

## Database

A repo on Postgres can keep its database changes as plain SQL in `data/`, at
its top or in one app:

```text
data/release-ddl.sql    schema changes waiting to ship
data/release-dml.sql    data changes waiting to ship
data/release.sql        runs those two
data/structure.sql      the schema today
```

Set `PGDATABASE` to your database, then run `bin/migrate <app>`. It works for
Rails, Python, TypeScript, JavaScript and Rust, and refuses a database on
another computer. Your own deploy ships the release.

## Layout

```text
bin/       runs each app's scripts
rails/     a tiny real Rails app, with its scripts in bin/
...        the same for each other language
data/      database changes, as SQL files
checks/    the checks that cover the whole repo
local/     the commands: start, commit, finish and the rest
.apps      lists the apps
```

Each app stands alone: its own scripts, tests, packages and versions. The
same code in two apps is on purpose, so nothing outside an app can break it.
