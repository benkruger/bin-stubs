---
name: full-audit
description: Run a full code audit of the current repo with parallel auditors and adversarial verifiers, report the findings one group at a time, then fix every finding by its cause with a reviewed diff. Use when the user asks for an audit, another audit, or to fix an audit's findings.
argument-hint: "[fix]"
---

# Full Audit

An audit finds real defects with real cases; a fix removes the cause of a
defect, not only the case reported. Every fix uses a real parser rather
than a pattern, and when findings stop dropping the audits stop for a
redesign. Run the audit with no argument; run `fix` to fix the latest
audit's findings.

A finding is something a person or an agent hits in normal work that does
harm: good work fails, bad work passes, work is lost, or a message, rule or
doc sends them the wrong way. It says who hits it and doing what, names the
cause, not the symptom, and points to a **real case**, what sets it off, of
one of these kinds:

- it is in the repo already; a false line in a rule or doc is its own case;
- a tool the repo supports generates it, or that tool's own docs show it;
- an everyday command or edit does it: quote it exactly, and say why someone
  does it.

With no real case there is no finding: a case the auditor made up to break
the code is not one, and neither is another spelling nobody would write, a
tool the repo does not support, behavior a rule or the README states on
purpose, or a missing test for a check that works. A finding keeps only the
forms that have a real case. There is no second list. An area with no
findings is a good result.

## Audit

1. **Freeze a copy.** Note the commit, then delete every earlier
   `{scratchpad}/audit*` folder; step 10 keeps what outlives an audit.
   Copy every tracked file, symlinks kept, to `{scratchpad}/audit{N}/src`,
   but leave out this skill's folder, its lines in `tests/copy-list` and
   the repo's `.claude/not-a-bug.md`, so no auditor sees step 8's lists.
   Auditors read and experiment only there; nothing touches the repo.
2. **Split into areas.** Read the repo's file list and cut it into about
   nine areas of comparable size by responsibility (for a gate kit: the
   dispatcher, the workflow and hooks, the guard suite, one per language
   family, and the shared test harness). Every tracked script belongs to
   exactly one area, and its twin test belongs to the same area; a file over
   ~1,500 lines gets an area of its own.
3. **Write the briefs.** List what the repo supports, from its README,
   rules and scripts: languages, tools, and kinds of repo. Copy
   `auditor-brief.md` and `verifier-brief.md` from this skill's folder into
   `audit{N}/`, filling in the repo, commit, copy path and that list. The
   brief is the auditor's whole context and names no earlier audit, finding
   or fix, so every audit is blind.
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
7. **Hand check.** Re-run the proof of every finding yourself; a proof
   whose output differs goes back to its verifier. Drop each FALSE claim
   and every finding left with no TRUE claim.
8. **Sift.** Look up each finding's real case yourself; drop the finding
   when the case is not where it says, or when unsure. Merge findings one
   fix would cure into one, whoever reported them, and check that each names
   its cause: what the code gets wrong, not what someone sees. Merge every
   wording mistake into one finding, but keep apart a rule that claims a
   check the code does not make.
   Then drop every finding that reports a behavior the user settled: one
   listed in `not-a-bug.md` in this skill's folder, which holds what
   bin-stubs settled, or in the repo's own `.claude/not-a-bug.md`. Never
   show or mention either list to an auditor or a verifier. Add an entry
   only when the user says a finding is not a bug: one line, the behavior
   and why it is right, in the repo's own list, or in this folder's when
   the repo is bin-stubs.
9. **Report.** Number the findings once across the whole audit, so a
   number names one finding, and write them all to `audit{N}/audit-{N}.md`.
   Give the user markdown tables, never in a code block:
   1. A summary table with columns #, Group, What it covers and Findings:
      one row per group, its plain-words scope and count, then a total
      row.
   2. Then the first group's table alone, `# | Problem | Example | Fix`,
      worst first, one terse plain-English line per finding: the cause, its
      real case, and what would change. Show the next group's when the user
      has answered this one.
10. **Log it.** The audit log is `~/.claude/projects/{project}/audit-log.md`,
    `{project}` being the repo's absolute path with each `/` as `-`. Copy
    the report and every findings and verified file to
    `~/.claude/projects/{project}/audit{N}/`. Read the log's last count,
    `Findings:` or `Serious:`, then append a heading
    `## Audit {N} — {date} — commit {sha}`, a line `Findings: {count}`
    ending `(baseline)` when the log had no entry, else `down from`,
    `up from` or `same as` the last count, and the summary table. Auditors
    and verifiers never see the log or a kept report.
11. **Converge or stop.** When the count is not lower than the last
    entry's, do not start a fix round: tell the user, and propose the
    redesign that removes the class (a real parser, the tool's own output,
    enforcement at a boundary that cannot be talked around, or a narrower
    claim), then wait for their go.

While waiting on agents, poll with a foreground `until` loop on the files
they write, so no turn ends with a status update.

## Fix

1. **One worktree per group, one commit per finding**, through the repo's
   own commit flow; land each group as one squash before starting the next.
2. **Pick the side.** When a rule or doc and the code disagree, work out
   from the other rules and the history which one is right, and fix the
   other; when that does not settle it, ask the user.
3. **Fix the cause.** Close every form of it that has a real case, and no
   other:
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
4. **Prove it, both ways.** Test the finding's real case once, in the test
   that already covers the behavior: it fails on the old code and passes on
   the new. Run clean code too (the repo's own files and the clean cases the
   verifier names) to show the fix fails nothing that works, but keep that
   run out of the suite. Add no test for any other form unless a normal repo
   hits it or it loses work. A rule a fix makes untrue changes in the same
   commit.
5. **Review each group once, before it lands.** Launch one fresh reviewer,
   with no view of your reasoning, on the group's diff and findings. Give it
   this skill's definition of a finding: it reports only what has a real
   case. Fix those, then land with no second review.
6. **Measure, don't guess.** A finding about speed lands only with a
   before-and-after timing that shows the gain; a fix that cannot win is
   reported as measured and left.
7. When every group has landed, run a fresh audit, then apply step 11 of
   the audit before any further fix round.
