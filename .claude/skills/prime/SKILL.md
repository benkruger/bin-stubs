---
name: prime
description: Set a repo up on bin-stubs, or update one already set up. Surveys the repo, measures it against the gate in a throwaway clone, reports, closes the distance, lands bin-stubs's files, tunes bin/ci and proves the gate sees every app.
argument-hint: "[path to the repo]"
disable-model-invocation: true
---

# Prime

Priming gives a repo bin-stubs's scripts, guards, hooks, skills and rules,
and brings the repo up to the bar they hold. One idea runs through it:
every mistake is caught at the earliest step that can catch it, and
bin-stubs's files land last. The repo learns everything the gate will fail
before one of its files changes.

Two programs give you facts and decide nothing:

- `bin/copy-list` prints every file a repo gets, with its hash.
- `bin/survey` prints what a repo is, using the code `bin/ci` uses to find
  apps, so it cannot disagree with the gate.

You read, decide, copy, merge and fix. The gate proves it.

## Never

- Change, trim or reorder a file that came from bin-stubs to fit the repo.
- Turn a check off, add an exemption or a suppression, narrow coverage,
  raise a cap or a time limit, or mark a test skipped.
- Get past a failing step with `--force` or `--no-verify`, or by leaving an
  app, a file or a test out of the run.
- Go past a `stop` line or a go point without the user's answer.
- Commit a key, a password or an env file so the clone can run.
- Edit bin-stubs's own folder.
- Get a command the user's settings refuse done another way. Hand the
  user the command and wait.

A check that fails code that is right is a defect in bin-stubs. Stop, show
the user the failing line and the code, and leave both as they are.

## The three folders

- `<B>` is bin-stubs: three folders above this file, which sits in
  `${CLAUDE_SKILL_DIR}`. It holds `bin/copy-list`.
- `<R>` is the repo. A path typed after `/prime` names it: `$ARGUMENTS`.
  With no path, it is the folder the session started in.
- `<W>` is a work folder you make in step 2 with `mktemp -d`.

A shell variable does not last from one command to the next, so write
each of the three out as a full path in every command.

Stop before step 1 when:

- `<R>` is `<B>`, or is not the root of a git repo;
- the first line `<B>/bin/copy-list` prints ends in `changed`: bin-stubs
  holds changes to files it ships, and the repo's list must name a real
  commit.

From step 4 on, work in a session started in `<R>`, so the repo's own
settings and hooks are the ones in force.

## Go points

Stop and wait for the user's answer at these three points, and at a
`stop` line:

1. after the report (step 3);
2. on each taken path: the repo's own file goes, or is renamed;
3. before landing (step 5), because landing pushes `main`.

## Steps

### 1. Survey

Changes nothing.

1. Run `<B>/bin/survey <R>` and keep what it prints. Each line that
   starts with `stop` is something bin-stubs has no answer for.
2. The languages are the words after the app names under `## apps`. Each
   `bin/copy-list` call below takes them, as in `bin/copy-list python
   rails`. With no app, it takes `shell`.
3. Read the repo's own gate: each taken script, the scripts in its
   manifests, its `Makefile` or task files, and each `hook:` and `ci:`
   file the survey names. List every check the repo runs today. Beside
   each, name the bin-stubs check that replaces it, or write `lost`.
4. Read its agent files: `CLAUDE.md`, `AGENTS.md`, its rules, its settings
   and each other agent's folder the survey names.

### 2. Measure

Changes nothing in the repo. It rehearses the whole prime in a throwaway
clone.

When the survey printed a `stop` line, skip this step: the report says
`not measured` under **The distance**, and the stops come first.

1. Make the work folder and the clone:

   ```bash
   mktemp -d
   git clone -q <R> <W>/clone
   ```

2. In the clone, do to each taken path what you will propose for it: the
   repo's own file goes or is renamed.
3. Move the repo's own rules out of the clone, into `<W>/rules`. A rule is
   the repo's own when `<B>/bin/copy-list` names no file at its path.
4. Copy bin-stubs's files in and write the list, in one command:

   ```bash
   mkdir -p "<W>/clone/tests"
   "<B>/bin/copy-list" <languages> >"<W>/clone/tests/copy-list"
   while IFS=$'\t' read -r sum mode group target source; do
     [ -n "$source" ] || continue
     mkdir -p "<W>/clone/$(dirname "$target")"
     cp -p "<B>/$source" "<W>/clone/$target"
   done <"<W>/clone/tests/copy-list"
   ```

5. Merge the files the repo keeps, as **Merging** says.
6. In the clone run `bin/dependencies`, then `bin/ci`. Read `bin/ci` by
   its PASS, FAIL and SKIP lines. Fix nothing yet.
7. When a step cannot start, do the least that lets it run and write it
   down as distance: a missing toolchain pin (the message says how to pin
   it), a tool the language's scripts call that the app does not install,
   a tool the survey says this computer lacks (the user installs it), a
   file the repo keeps out of git (copy it in as the repo's README says;
   never commit it).
8. Count every failure by app, step and kind: files to format; lint
   findings by rule; build errors; failing tests; sources with no twin
   test; sources under the coverage bar; and each guard failure by kind
   (comments, suppressions, skipped tests, big files, script standards,
   Markdown).
9. Stage the clone so later edits stand out: `git -C <W>/clone add -A`.

### 3. Report

Changes nothing in the repo. Write one file, `<W>/report.md`, under the
headings in **The report**. Tell the user its full path, give them the
stops, the taken paths and the counts in a few lines, and stop for a go.

A `stop` line ends the prime here until it is gone. For a package manager
or a test tool the language's scripts do not use, the choice is the
user's: move the app to the language's tools, or wait until bin-stubs
learns the tool. For an app `bin/ci` cannot see, the user moves it to the
root or a top-level folder. Run `/prime` again once a stop is gone.

### 4. Close the distance

Changes the repo's own code, on `main`, the way the repo lands a change
today, as agreed under **Decisions** (its commit script, a pull request,
a plain commit). Keep to it.

Take the report's order of work one line at a time. One line is one kind
of fix in one app, and one change:

1. Make the fix in the clone, where the scripts are. Check it with the
   one script that owns it: `bin/format <path>`, `bin/lint <path>`,
   `bin/build <path>` or `bin/test <path>`.
2. List what the fix changed: `git -C <W>/clone diff --name-status` and
   `git -C <W>/clone ls-files --others --exclude-standard`.
3. Carry those files, and only those, to the same paths in the repo: copy
   each changed or new file, delete each deleted one. bin-stubs's files
   and the merged files stay behind; they land in step 5.
4. Land the change in the repo, then run `git -C <W>/clone add -A`.

A fix the repo's own gate refuses waits for step 5: leave it in the
clone, and it lands on the `prime` branch with bin-stubs's files.

When the list is done, delete the clone, repeat step 2 from a fresh one
and go on only when its `bin/ci` passes with no edit made there. Anything
that still fails is a new line of work.

### 5. Land

Changes the repo: one branch holds bin-stubs's files and the merges.

1. The repo is on `main`, clean and up to date. Start the branch at the
   root: `git -C <R> switch -c prime`.
2. Do to each taken path what the user agreed.
3. Move the repo's own rules out, to `<W>/rules`.
4. When the survey showed a `core.hooksPath` other than `.githooks`, name
   each hook it ran and what replaces it; with the user's go, run
   `git -C <R> config --unset core.hooksPath`. `bin/commit` then points it
   at `.githooks`.
5. Copy bin-stubs's files in and write the list: step 2's command with
   `<R>` in place of `<W>/clone`.
6. Carry the merged files over from the clone that passed. Once the
   settings arrive, their hooks are in force in this session: from here
   on, run only the repo's `bin/` scripts.
7. In the repo run `bin/dependencies`, then `bin/ci`. Every line reads
   PASS.
8. Commit with `bin/commit --no-push prime`, the message on its standard
   input.
9. Bring the repo's own rules back as **The repo's own rules** says, one
   rule to a commit, each with `bin/commit --no-push prime`.
10. Stop for a go. Show `git -C <R> log --oneline main..prime` and say
    whether `main` has an upstream: `bin/merge` pushes to it.
11. Run `bin/merge prime`, the message on its standard input, then
    `bin/cleanup prime`. `main` now holds one new commit, and `bin/ci`
    passes on it.

### 6. Tune

Follow `.claude/skills/tune-ci/SKILL.md`, which the repo now holds. Give
the user each app's measured time from the table `bin/tune` prints.

### 7. Prove

A gate that passes proves nothing until it has failed. Show that it sees
every app.

1. Run `bin/start prove`, then work in `.worktrees/prove`.
2. In each app plant one fault only that app's steps can catch: a new,
   empty source file with no twin test. In a Rust or Swift app, whose
   tests are not paired with sources by path, add a function no test
   calls to one source.
3. Run `bin/ci --changed`. Every app must read FAIL, and the output must
   name each planted file, as in `no mirrored test for <file>`. An app
   that reads PASS or SKIP is one the gate does not see: stop and tell
   the user.
4. Remove every plant, check that `git status` shows nothing and return
   to the root. `bin/cleanup` keeps a branch with no commit, so run
   `git worktree remove .worktrees/prove` first, then `bin/cleanup prove`.

Then tell the user what changed for the team, from the report's "Gains
and gives up".

## The report

`<W>/report.md` holds these headings, in this order, each with `none`
when empty:

1. **Stops.** Every `stop` line, as printed, and the choice it leaves.
2. **Taken paths.** Each path of bin-stubs's the repo already uses, what
   the repo's file does today, and what you propose: it goes, or it is
   renamed to a name you give.
3. **Gains and gives up.** What changes for the team:
   - `bin/dependencies` moves every package to its newest version;
   - code carries no comments;
   - every source has one twin test at a fixed path;
   - every source is held to full coverage;
   - every lint rule is on, and a warning fails;
   - no authored file passes 65,536 bytes;
   - commits go only through `bin/commit`, and a branch lands on `main`
     as one squash;
   - each check the repo runs today that is `lost`, and each config the
     survey says its scripts do not read.
4. **The distance.** The counts from step 2, by app, step and kind.
5. **The merges.** What each kept file gains, each rule that is dropped,
   moved or cut, and each hook and CI file that changes.
6. **Decisions.** Each choice only the user can make, such as the
   toolchain version to pin, what happens to a check marked `lost`, or how
   a change lands in this repo. Number them and give each one
   recommendation, so a plain "go" accepts them all.
7. **The order of work.** The lines step 4 will take, cheapest and most
   mechanical first: toolchain pins and packages, formatting, lint,
   build, comments and suppressions, twin tests and coverage, big files.

## Merging

The repo keeps seven kinds of file. Add to them; replace none.

- `.ci-inputs`: write one in the folder of each app that uses a file outside
  it, one path a line from that folder: code it imports, a local package, a
  config its own config extends, or one above it that its tools read, as in
  `../shared` or `../.editorconfig`. A change there then runs the app again.
  Show each list in the report. An app that uses nothing outside gets none.
- `.languages`: write it from what the repo already uses, one language a
  line: `shell`, and each language `tests/guards` then names. Show the user
  the list in the report. On a second prime it stays as it is.
- `.gitignore`: add each line `<B>/bin/copy-list --ignore` prints that it
  lacks.
- `.gitattributes`: add each line `<B>/bin/copy-list --attributes
  <languages>` prints that it lacks.
- `.claude/settings.json`: start from what `<B>/bin/copy-list --settings
  <languages>` prints. Add the repo's own allow and deny entries, its own
  hooks beside bin-stubs's, and its other keys. Leave out only what the
  guards fail, and name each in the report.
- `CLAUDE.md`: the repo's own. It leads with one H1, stays within 400
  lines and 12,000 characters, and names no rule file. With none, write
  one that holds only what is true of this repo alone. Fold what
  `AGENTS.md` says into it; whether `AGENTS.md` then goes is the user's
  call.
- CI files: each is the repo's own. Say what it runs today, and propose
  that it run `bin/dependencies` and `bin/ci`; change it only on a go.
  Say which of its jobs bin-stubs's files would break, and whether a push
  to `main` publishes or deploys, since steps 4 and 5 push.

## The repo's own rules

bin-stubs's rules and the repo's sit side by side in `.claude/rules/`.

- A rule bin-stubs now supplies is dropped: the copy replaces a file of
  the same name. Lines true only of this repo, read from the file as
  `main` holds it, move to a rule under a name of the repo's own.
- A rule in a folder inside `.claude/rules/` moves up into it.
- A rule the survey shows over a cap is cut, or split by topic.
- Rules read at the start share 12,000 characters with bin-stubs's; the
  survey gives the sum. Over that, scope a rule to its files with `paths:`
  or cut it.
- The first commit on `prime` leaves every one of them out. Each returns
  in its own commit, so the reviewer in `bin/commit` reads one at a time.
  The landing squashes them, so `main` never lacks one.

## Updating

A second `/prime` on a primed repo is an update. Pull bin-stubs first.

- The survey's `primed:` line names the commit the repo holds, and its
  `files:` line counts what an update copies and replaces.
- A file under `## taken paths` that "differs" was changed in the repo.
  The update replaces it; a change worth keeping goes to bin-stubs.
- A file the old list names and the new one does not is deleted.
- The steps are the same. Step 5 uses the repo's own loop: `bin/start
  prime`, the copy in `.worktrees/prime`, `bin/commit`.
- To land it, run `git worktree remove .worktrees/prime` and `git switch
  prime` at the top of the repo, then step 11, so the new `bin/merge` runs
  and not the one the update replaces.
