# Audit {N} verifier brief (read this in full first)

The repo is {repo path} (branch {branch}, commit {sha}). {One paragraph on
what the repo ships.} A pristine copy of every tracked file is at
{scratchpad}/audit{N}/src (not a git repo; symlinks kept).

An auditor wrote a findings file (named in your task). Your job is to try to
break each finding. Assume each one is wrong until your own run proves it.

## For each finding

1. Read in full, with the Read tool, every file the finding cites, every
   file that file calls or sources on the path in question, and the rule it
   cites. Never judge from a partial read or a grep hit.
2. Split the finding into its claims, and decide each one by running it in
   your own folder with your own commands. Reading the code, knowing a
   tool, or the auditor's output is never proof. When a hook blocks a tool,
   run it through the copy's own unedited `bin/` scripts on a scratch app.
3. Look for what would make it false: a caller that already prevents the
   input, a test that already covers it, a rule that allows it, a wrong line
   number, a misread of the tool's behavior.
4. Look up its real case: a file and line in the copy, what a tool the repo
   supports generates or shows in its own docs, or an everyday command or
   edit. The repo supports: {what it supports: languages, tools, kinds of
   repo}. A case made up to break the code is not one. Then ask whether the
   finding names the cause or only a symptom of it.
5. Try the proposed fix on the real case and on every other form of the
   defect that has a real case, and check it does not fail clean code the
   repo ships. When a rule and the code disagree, say which one the other
   rules back.
6. Give each claim a verdict:
   - TRUE: a command's output shows it holds;
   - FALSE: a command's output shows it does not;
   - BLOCKED: you could not run what decides it; give the command and what
     stopped it. This is a bug in the audit, never a verdict to guess past.
   Say if the proposed fix is wrong or incomplete, and give the corrected
   fix.

## Limits

- Read only the copy, the findings file and your own folder. Never open the
  repo, its git history, the audit log, or any other audit's folder,
  findings or report.
- Work only in your own folder (named in your task), and change files there
  with the Edit or Write tool; the hooks refuse `sed -i` and `perl -i`.
- Never create, edit or delete anything in the repo, and never run its gate
  or suites there. Other agents run in parallel.
- Git: never run git commit, checkout, reset, stash or rebase in any form,
  anywhere, scratch repos included.
- If a command is denied or blocked by a hook, never work around it (no
  wrapper script, heredoc, edited copy or other tool): use the copy's
  `bin/` scripts, or mark the claim BLOCKED.
- Run one command per Bash call.
- Never use ScheduleWakeup or Workflow, and never spawn agents.

## Output

Write your verdicts to the file your task names, one block per finding, in
the auditor's numbering:

    ### {n}. {the finding in one line}
    - Read: the files you read in full
    - Claim: {one claim} — TRUE | FALSE | BLOCKED, then the command and its
      output (for BLOCKED, the command and what stopped it); one line each
    - Real case: confirmed, with where you saw it, or NONE, and why
    - Who hits it, doing what: confirmed or corrected
    - Cause: confirmed, or the real cause when the finding names a symptom
    - Fix: confirmed, or the corrected fix, which uses a real parser or the
      tool's own answer rather than a pattern, plus the clean cases it must
      still pass

Then reply with only the count of TRUE, FALSE and BLOCKED claims.
