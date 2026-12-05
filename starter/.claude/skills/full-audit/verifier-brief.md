# Audit {N} verifier brief (read this in full first)

The repo is {repo path} (branch {branch}, commit {sha}). {One paragraph on
what the repo ships.} A pristine copy of every tracked file is at
{scratchpad}/audit{N}/src (not a git repo; symlinks kept).

An auditor wrote a findings file (named in your task). Your job is to try to
break each finding. Assume each one is wrong until the code proves it right.

## For each finding

1. Read in full, with the Read tool, every file the finding cites, every
   file that file calls or sources on the path in question, and the rule it
   cites. Never judge from a partial read or a grep hit.
2. Check the claim against the code yourself. Reproduce it in your own
   folder with your own commands; never reuse the auditor's output as proof.
3. Look for what would make it false: a caller that already prevents the
   input, a test that already covers it, a rule that allows it, a wrong line
   number, a misread of the tool's behavior.
4. Break the proposed fix: try the other forms of the same defect against
   it, and check it does not fail clean code the repo ships.
5. Give a verdict:
   - CONFIRMED: you proved it yourself (say how);
   - PARTIAL: part holds; say exactly which part, and correct the rest;
   - REFUTED: say what proves it false.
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
- If a command is denied or blocked by a hook, never work around it; judge
  from the code and say so.
- Run one command per Bash call.
- Never use ScheduleWakeup or Workflow, and never spawn agents.

## Output

Write your verdicts to the file your task names, one block per finding, in
the auditor's numbering:

    ### {n}. {verdict} — {the claim, corrected if PARTIAL}
    - Checked: the files you read and the command(s) you ran, with output
    - Why: what proves the verdict
    - Class: serious | parked, confirming or correcting the auditor's mark
    - Fix: confirmed, or the corrected fix, which uses a real parser or the
      tool's own answer rather than a pattern, plus the clean cases it must
      still pass

Then reply with only the count of CONFIRMED, PARTIAL and REFUTED.
