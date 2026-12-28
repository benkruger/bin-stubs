---
name: full-audit
description: Audit every file of the current repo against a fixed rubric, so the same code always gives the same findings, then fix every finding by its cause with a reviewed diff. Use when the user asks for an audit, another audit, or to fix an audit's findings.
argument-hint: "[fix]"
---

# Full Audit

The audit answers a fixed list of checks for every item in the repo, and agents
read every file in full. Each step of it has its own rubric in `rubrics/`.
Every finding is wrong today and can be fixed. Run it with no argument; run
`fix` to fix the latest audit's findings.

Only the Architecture and Simplify steps are written so far. Say so in every
report: the other steps `maintaining.md` names were not audited. To add a step
or make one better, follow `maintaining.md`. Read what the audit is for there
before changing anything in this folder.

## Audit

`audit` is the script in this skill's folder.

1. **Prepare.** Commit first: the audit copies the last commit. Run
   `audit prepare`, or `audit prepare simplify` for that step alone. It
   makes a new folder in the branch's own temp folder, which `bin/complete`
   deletes, and prints its path. It copies the code there, lists the items and
   splits the files into parts, each file in exactly one.
2. **Launch one new agent per part, all at once,** in the background, each
   with this prompt, only the part's number changed. `{audit}` is the folder
   the script printed, and `{skill}` this skill's folder.

   > Follow {audit}/reader-brief.md. Read it in full first. The rubrics are in
   > {audit}/rubrics. The copy of the code is {audit}/src. Your part's
   > folder is {audit}/parts/{N}. Your read command is
   > `{skill}/audit read {audit} {N}`. Prohibited: git commands, running the
   > copy's scripts or tests, chained commands, printing the environment,
   > getting a refused command done another way, starting agents, timers,
   > opening any other folder beside the ones named here, and writing anything
   > but answers.tsv and notes.md in your part's folder.

3. **Check the reading.** Run `audit unread {audit}`. For a file not handed
   out in full, write `0` to `given` in its part's folder, launch a new agent
   on the whole part, and count nothing of the first one's.
4. **Read every `notes.md`.** An item no rule settles, a missing item or a
   wrong worked-out answer is a fault in the rubric: follow `maintaining.md`.
5. **Report.** Run `audit report {audit}`. It names an item left with no
   answer, or prints the table of checks to show the user, and writes each
   finding to `{audit}/findings.tsv`. Before showing it, name the fix of every
   finding. One with no fix, or no harm today, is a fault in the rubric, not
   in the code: follow `maintaining.md`, and do not report it.
   Leave out a finding the user has settled: one listed in
   `not-a-bug.md` in this skill's folder, which holds what bin-stubs settled,
   or in the repo's own `.claude/not-a-bug.md`. Add an entry only when the
   user says a finding is not a bug: one line, the behavior and why it is
   right, in the repo's own list, or in this folder's when the repo is
   bin-stubs. No agent is told of either list.
6. **Look at the whole repo.** Group the findings, and ask of each group:
   "What one design mistake caused all of these?" Report each mistake first,
   then its findings.

## Fix

1. **Plan first.** Take the report's groups, and show the user how each design
   mistake is fixed: one fix often clears many findings.
2. **One worktree per group, one commit per fix**, through the repo's own
   commit flow; land each group as one squash before starting the next.
3. **Pick the side.** When a rule or doc and the code disagree, work out from
   the other rules and the history which one is right, and fix the other; when
   that does not settle it, ask the user.
4. **Fix the cause:**
   - use a real parser or the tool's own answer (Python's `ast`, the
     TypeScript compiler, a TOML library, `cargo metadata`, `git config`)
     rather than a regex; a fix never adds or widens a regex scanner;
   - when no parser exists, narrow what the check and its rule claim;
   - allow a known-good list rather than ban a list of bad ones;
   - enforce at a boundary that cannot be talked around rather than by
     matching command text.
5. **Prove it, both ways.** Test one normal case that passes and one that
   fails, in the test that already covers the behavior. Run the repo's own
   clean code too, to show the fix fails nothing that works. A rule a fix
   makes untrue changes in the same commit.
6. **Review each group once, before it lands.** Launch one new reviewer on the
   group's diff, with no view of your reasoning. It reports only what the
   rubric fails or what breaks in normal work. Fix those, then land.
7. **Measure, don't guess.** A change made for speed lands only with a
   before-and-after timing that shows the gain.
8. When every group has landed, run the audit again. It finds close to zero.
   A finding that is still there was not fixed, or its check is wrong.
