---
name: tune-ci
description: Find the fastest bin/ci settings for this computer and save them in .ci-knobs. Use when a repo is first set up, when this computer has no line in .ci-knobs, or when bin/ci has slowed.
---

# Tune CI

`bin/ci` is only as fast as its settings for how many things run at once,
and the fastest values differ by computer and by repo. `bin/tune` measures
them on this computer; this skill says when to run it and what to do with
what it prints.

## When

- The repo has just been set up.
- `.ci-knobs` has no line for this computer: no line starts with the id
  `bin/_ci-timeout --machine` prints.
- `bin/ci` has slowed, or the repo has gained apps or many tests.

## Steps

1. Start a branch with `bin/start tune-ci` and work in
   `.worktrees/tune-ci`.
2. Run `bin/ci`. `bin/tune` stops at its first run when `bin/ci` fails, so
   fix a failure first.
3. Run `bin/tune` in the background and wait for it. It copies the repo to
   a temp folder and runs the whole `bin/ci` there dozens of times, so it
   takes that many times as long as one run. Run nothing else on the
   computer meanwhile: other work changes the times it measures.
4. Show the user the table it prints: every setting it tried with the
   fastest first, the row marked `the formula`, and any row marked
   `failed`.
5. A `failed` row is a test or tool that breaks when that many things run
   at once. Report it as a defect to fix; the setting is never saved.
6. Commit `.ci-knobs` with `bin/commit`, then land the branch with
   `bin/complete`.

## What it saves

- `.ci-knobs` holds one line per computer: its id, then `name=value` for
  each setting `bin/tune` timed, as in `200854e0c7cd files=27 steps=4`.
- The settings are `apps`, `files`, `steps`, `batches`, `tests` and
  `tools`. `bin/tune` times only the ones this repo's apps read.
- A setting comes from `BIN_KNOB_<NAME>` in the environment first, then
  this computer's line, then a formula on the CPU count. A computer with no
  line runs on the formulas.
- Only `bin/tune` writes a line. Never write one by hand or copy another
  computer's: a line is worth keeping only because it was measured.
