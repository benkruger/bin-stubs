# bin-stubs

This repo makes the scripts, checks, rules and commands that other repos run.

## What Matters

- Build for thousands of ordinary repos, not for this one.
- A check that fails clean code is a worse bug than one that misses a rare
  mistake.

## Where Things Are

- Each language folder, such as `rails/`, is a tiny real app. Its `bin/` is
  what a repo in that language gets. The `bin/` in its tests folder tests
  those scripts, and no repo gets it.
- `checks/bin/` is the guards every repo gets. `checks/test/` tests them, the
  root `bin/`, the hooks and the skills, and no repo gets it.
- `data/` is the empty start of a repo's database changes. It has no scripts
  or tests: each server language's `bin/migrate` runs it.
- `local/` holds the commands, such as `start` and `finish`, and their tests
  in `local/test/`. They are installed on a computer, and no repo gets them.
  A repo does get a copy of `app.sh` and `gate.sh` from `local/lib/` in each
  app; here the apps link to them.
- `bin/copy-list` prints every file a repo gets. A rule whose name starts
  with `bin-stubs-` stays here; one that starts with `data-` goes only to a
  repo with a `data/` folder; write any other for the repos that get it.

## Running Things

- After a change to `local/commands/` or `local/lib/` lands, run
  `local/bin/install` from the repo root.
