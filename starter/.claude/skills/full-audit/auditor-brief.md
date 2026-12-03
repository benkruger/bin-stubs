# Audit {N} brief (read this in full first)

The repo is {repo path} (branch {branch}, commit {sha}). {One paragraph on
what the repo ships and which suites prove it.} A pristine copy of every
tracked file is at {scratchpad}/audit{N}/src (not a git repo; symlinks
kept).

## How to read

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
- a rule claim the code does not hold, or a "fails X" claim with no
  planted violation proving it. Rules name their checks instead of
  describing them: confirm every check a rule names (a symbol, a variable,
  a path) exists and fails what the rule says;
- a constraint the code enforces that neither a rule nor the check's
  failure message tells the agent before it breaks it;
- a file or rule that breaks a rule;
- parity gaps the rules say must not exist;
- dead code, repeated work, temp files that leak, races, quoting bugs;
- a way around a hook, permission or review that should hold.

For each defect, try the other spellings and forms of the same thing and
report the whole class, not the first instance.
Not: style preferences, "could be clearer", or speculative hardening with
no concrete failing input.

Mark each finding **serious** or **parked**, with one line of reason.
Serious: a regression a recent fix caused; a check that fails clean code a
real repo would write, including on a machine under ordinary load or with
a cold cache; an escape a person would plausibly write while
working normally; a rule claim the code does not hold. Parked: another
spelling nobody would plausibly write, or a missing test for a check that
works. When unsure, mark it parked. Look hardest for serious ones; a fix
that adds or widens a regex is itself a finding when a real parser or the
tool's own answer exists.

## Prove each finding before you report it

Reproduce it where you can, otherwise cite the exact lines that prove it.
Drop anything you cannot prove. Mark each one "tested" (with the command
and its output) or "read" (with the lines and the reasoning).

When your own read is done, read the previous audit's table at {path}. Do
not re-report a finding unless its fix is incomplete or broke something; say
so when it is. Code added by the last round of fixes has never been audited.

## Experiments

- Work only in your own folder under {scratchpad}/audit{N}/ (named in your
  task). Copy what you need there, and change files there with the Edit or
  Write tool; the hooks refuse `sed -i` and `perl -i`.
- Never create, edit or delete anything in the repo, and never run its gate
  or suites there. Other auditors run in parallel.
- Git: never run git commit, checkout, reset, stash or rebase in any form,
  anywhere, scratch repos included. If a repro needs a commit, mark the
  finding "read".
- If a command is denied or blocked by a hook, never work around it (no
  wrapper script, heredoc or other tool): mark the finding "read".
- Run one command per Bash call.
- Never use ScheduleWakeup or Workflow, and never spawn agents.

## Output

Write your findings to the file your task names, then reply with only: each
file you read in full with its line count, and the number of findings.

Each finding in the file:

    ### {n}. {one-line claim}
    - Where: path:line(s)
    - Failure: concrete input or state -> wrong result
    - Evidence: tested (command + output) | read (lines + reasoning)
    - Class: serious | parked, and why
    - Fix: the smallest change that closes the whole class, using a real
      parser or the tool's own answer rather than a pattern
    - Rule: the rule file and statement it breaks, if any
