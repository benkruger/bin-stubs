---
name: full-audit
description: Run a full code audit of the current repo with parallel auditors and adversarial verifiers, report a numbered findings table, then fix every finding by class with a reviewed diff. Use when the user asks for an audit, another audit, or to fix an audit's findings.
argument-hint: "[fix]"
---

# Full Audit

An audit finds real defects with concrete failing cases; a fix closes the
whole class a defect belongs to, never just the reported instance. Only
serious findings are fixed, every fix uses a real parser rather than a
pattern, and when serious findings stop dropping the audits stop for a
redesign. Run the audit with no argument; run `fix` to fix the latest
audit's serious findings.

A finding is **serious** when it is one of:

- a check that fails clean code the repo ships or a real repo would write,
  including on a machine under ordinary load or with a cold cache;
- an escape a person would plausibly write while working normally;
- a rule claim the code does not hold.

Everything else is **parked**: another spelling nobody would plausibly
write, or a missing test for a check that works. Parked findings stay in
the table and are never fixed in a fix round.

## Audit

1. **Freeze a copy.** Note the commit, then delete every earlier
   `{scratchpad}/audit*` folder; only the audit log outlives an audit.
   Copy every tracked file, symlinks kept, to `{scratchpad}/audit{N}/src`.
   Auditors read and experiment only there; nothing touches the repo.
2. **Split into areas.** Read the repo's file list and cut it into about
   nine areas of comparable size by responsibility (for a gate kit: the
   dispatcher, the workflow and hooks, the guard suite, one per language
   family, and the shared test harness). Every tracked script belongs to
   exactly one area, and its twin test belongs to the same area; a file over
   ~1,500 lines gets an area of its own.
3. **Write the briefs.** Copy `auditor-brief.md` and `verifier-brief.md`
   from this skill's folder into `audit{N}/`, filling in the repo, commit
   and copy path. The brief is the auditor's whole context and names no
   earlier audit, finding or fix, so every audit is blind.
4. **Launch one auditor per area, all at once**, in the background. Each
   task names its file set, its experiment folder `audit{N}/{area}/` and
   its findings file `audit{N}/{area}-findings.md`, and restates every
   prohibited action.
5. **Verify as findings land.** When an area's findings file exists, launch
   its verifier at once (split an area with 15 or more findings across two
   verifiers by number). Each verifier assumes every finding is wrong,
   decides each claim in it TRUE or FALSE from the output of its own
   commands, and writes them plus a corrected fix to
   `audit{N}/{area}-verified.md`. Reading the code or knowing a tool is
   never proof.
6. **Unblock.** A claim marked BLOCKED, one no verifier could decide, is a
   bug in this skill. Fix the skill and the audit's briefs so the check
   can run (the route to the tool, a fixture, or a tool the user installs
   from a `! <command>` you give them), then re-run that verifier. Nothing
   is reported while any claim is BLOCKED.
7. **Hand check.** Re-run the proof of every serious finding yourself; a
   proof whose output differs goes back to its verifier. Drop each FALSE
   claim and every finding left with no TRUE claim; merge findings that
   several auditors reported.
8. **Classify.** Mark each surviving finding serious or parked, with the
   reason, by the definitions above. When unsure, it is parked.
9. **Report.** Number the findings once across the whole audit, so a
   number names one finding. Write `audit{N}/audit-{N}.md`, and give the
   user the same report as markdown tables, never in a code block:
   1. A summary table with columns #, Group, What it covers, Serious,
      Parked and Total: one row per group, its plain-words scope and
      counts, then a total row.
   2. Then one table per group, `# | Finding | Class`, serious rows first,
      one terse plain-English line per finding holding only its TRUE
      claims.
10. **Log it.** The audit log is `~/.claude/projects/{project}/audit-log.md`,
    `{project}` being the repo's absolute path with each `/` as `-`. Read
    its last entry's serious count, then append a heading
    `## Audit {N} — {date} — commit {sha}`, a line `Serious: {count}`
    ending `(baseline)` when the log had no entry, else `down from`,
    `up from` or `same as` the last count, and the summary table. Auditors
    and verifiers never see the log.
11. **Converge or stop.** When the serious count is not lower than the last
    entry's, do not start a fix round: tell the user, and propose the
    redesign that removes the class (a real parser, the tool's own output,
    enforcement at a boundary that cannot be talked around, or a narrower
    claim), then wait for their go.

While waiting on agents, poll with a foreground `until` loop on the files
they write, so no turn ends with a status update.

## Fix

1. **Serious findings only. One worktree per group, one commit per
   finding**, through the repo's own commit flow; land each group as one
   squash before starting the next.
2. **Fix the class.** Before writing a fix, name the class the finding
   belongs to and close all of it:
   - use a real parser or the tool's own answer (Python's `ast`, the
     TypeScript compiler, a TOML library, `cargo metadata`, `git config`)
     rather than a regex; a fix never adds or widens a regex scanner;
   - when no parser exists, narrow what the check and its rule claim
     rather than widen a pattern;
   - allow a known-good list (options, forms, names) rather than ban a
     list of bad ones;
   - enforce at a boundary that cannot be talked around rather than by
     matching command text.
   Use the verifier's corrected fix, not the auditor's first proposal.
3. **Prove it, both ways.** Every fix lands with a test that fails on the
   old code and passes on the new, and a run on clean code (the repo's own
   files and the clean cases the verifier names) that shows it fails
   nothing that works; keep both outputs. A rule a fix makes untrue changes
   in the same commit.
4. **Review the diff before it lands.** Launch a fresh reviewer, with no
   view of your reasoning, on the commit's diff and the finding: it tries to
   break the fix with forms the test does not cover. Fold its findings into
   the same commit, then commit.
5. **Measure, don't guess.** A finding about speed lands only with a
   before-and-after timing that shows the gain; a fix that cannot win is
   reported as measured and left.
6. When every group has landed, run a fresh audit, then apply step 11 of
   the audit before any further fix round.
