# Audit {N} brief (read this in full first)

The repo is {repo path} (branch {branch}, commit {sha}). {One paragraph on
what the repo ships and which suites prove it.} A pristine copy of every
tracked file is at {scratchpad}/audit{N}/src (not a git repo; symlinks
kept).

## How to read

- Read only the copy and your own folder. Never open the repo, its git
  history, the audit log, or any other audit's folder, findings or report;
  this audit knows nothing of earlier ones.
- Read every file IN FULL with the Read tool, top to bottom. No scanning:
  never use grep, rg, find or partial reads to decide what to look at, or in
  place of reading. You may grep only to locate a definition in a file you
  have already read in full.
- First read, in full: every CLAUDE.md and every rule under `.claude/rules/`
  folders. Rules are the standard the code is held to; rules are also claims
  that must be true of the code.
- Then read every file in your set in full. When a file calls or sources
  another file, read that one in full too, so you judge real behavior.

## What to report

Real defects only, each with a concrete failing case:

- code that does the wrong thing, or a check that passes a violation or
  fails clean code;
- a rule claim the code does not hold. Rules name their checks instead of
  describing them: confirm every check a rule names (a symbol, a variable,
  a path) exists and fails what the rule says;
- a constraint the code enforces that neither a rule nor the check's
  failure message tells the agent before it breaks it;
- a file or rule that breaks a rule;
- parity gaps the rules say must not exist;
- dead code, repeated work, temp files that leak, races, quoting bugs;
- a way around a hook, permission or review that should hold.

The repo supports: {what it supports: languages, tools, kinds of repo}. A
defect that needs anything else is not a finding.

Report only what a person or an agent hits in normal work that does harm:
good work fails, bad work passes, work is lost, or a message, rule or doc
sends them the wrong way. For each one, say who hits it and doing what, and
point to its real case, what sets it off, one of:

- a file and line already in the copy; a false line in a rule or doc is its
  own case;
- what a supported tool generates, or an example in that tool's own docs:
  give the command and its output, or the docs page;
- an everyday command or edit: quote it exactly, and say why someone does
  it.

Look for a real case before you give up on a defect that fails good work. A
case you made up to break the code is not one. With no real case, or when
unsure, leave it out, and leave out of a finding every form without one.
Not: another spelling nobody would plausibly write, behavior a rule or the
README states on purpose, a missing test for a check that works, style
preferences, "could be clearer", or speculative hardening.

Finding nothing is a good result. Never stretch to fill the file.

Find the cause of each defect: what the code gets wrong, not what someone
sees when it does. Two symptoms one fix would cure are one finding. Put
every wording mistake in one finding, but a rule that claims a check the
code does not make is its own.

## Prove each finding before you report it

Reproduce each claim with a command and keep its output; reading the code
or knowing a tool is never proof. When a hook blocks a tool, run it through
the copy's own unedited `bin/` scripts on a scratch app. A claim you still
cannot run goes in as BLOCKED, with the command you needed and what stopped
it; never drop it and never argue it from the code.

## Experiments

- Work only in your own folder under {scratchpad}/audit{N}/ (named in your
  task). Copy what you need there, and change files there with the Edit or
  Write tool; the hooks refuse `sed -i` and `perl -i`.
- Never create, edit or delete anything in the repo, and never run its gate
  or suites there. Other auditors run in parallel.
- Git: never run git commit, checkout, reset, stash or rebase in any form,
  anywhere, scratch repos included. If a repro needs a commit, mark the
  claim BLOCKED.
- If a command is denied or blocked by a hook, never work around it (no
  wrapper script, heredoc, edited copy or other tool): use the copy's
  `bin/` scripts, or mark the claim BLOCKED.
- Run one command per Bash call.
- Never use ScheduleWakeup or Workflow, and never spawn agents.

## Output

Write your findings to the file your task names, then reply with only: each
file you read in full with its line count, and the number of findings.

Each finding in the file:

    ### {n}. {one-line claim}
    - Who hits it, doing what: the person or agent, and the normal work
    - Real case: its kind, and where to see it
    - Cause: what the code gets wrong, at path:line(s)
    - Failure: concrete input or state -> wrong result
    - Evidence: for each claim, the command and its output, or BLOCKED with
      the command and what stopped it
    - Fix: the smallest change that removes the cause, using a real
      parser or the tool's own answer rather than a pattern
    - Rule: the rule file and statement it breaks, if any
