# Maintaining the Audit

How to add a step to the audit, or make one better, so that audits of the same
code find the same things.

## What the audit is for

- The point of Simplify is code that is not over-engineered.
- The same code always gets the same findings.
- Everything in it is forward facing: it solves the problem itself, and does
  not just patch a specific problem already fixed.
- Everything in it is generic: the same rules work in any repo, org, harness,
  agent and model, and each one covers the whole problem, not one example of
  it.
- It is built to run on three things, with the same rules for each:
  - an entire repo: the entire code base;
  - a PR: all the code in its commits;
  - a single commit: the code in that commit.
- It will review every PR, and may become part of `bin/ci`.

Only the entire repo works today. Make no change that gets in the way of the
rest.

## What each file does

- `rubrics/`: one file per step, holding its checks. Each says what gets an
  answer, the words allowed, and which fact decides.
- `items`: prints every item of a step to answer, so no auditor chooses what to
  look at. It answers an item itself only when a script can be right every
  time.
- `reader-brief.md`: how an auditor reads, answers and proves it, in any step.
- `audit`: copies the code and splits it into parts, hands every line to the
  auditors and records it, shows three audits side by side and counts the
  findings.

The steps are Architecture, Simplify, Test Coverage, Linting, Right Verdicts,
Lost Work, True Docs and messages, Same in Every Language, Speed and Security.
Only Architecture and Simplify are written.

## Add one step at a time

1. Agree with the user what the step covers: a table of what, why and how.
2. Start each check with two lines. `Wrong today:` says what harm a failure
   does now, in this code or in normal code of a repo that uses it. `Fix:`
   says how any failure is cleared, so the next audit passes it. When you
   cannot write both, there is no check. `audit report` refuses a check that
   lacks either.
3. Leave out what `bin/ci` already fails.
4. Write each check so its answer is `pass` or `fail`, decided by a fact with
   a file and a line. "Is it good?" is not a check.
5. Make `items` print the items, numbered as the rubric numbers the check. A
   person's search is never the list.
6. Run the step as below before starting the next one.

## Run three audits and learn from them

1. Delete every earlier audit of the step. Nothing from one is used.
2. Run three new audits of one commit, each with new agents, with
   `audit prepare {step}`, so only that step is asked. Tell the agents nothing
   of other audits or of the answers expected.
3. Compare only when all three are done, and change nothing until then. A fault
   an agent notes on the way is kept for the report.
4. Run `audit compare {first} {second} {third}`. It shows the findings of all
   three side by side. Agents word one problem in different ways, so match them
   by hand.
5. Check every finding by hand, and sort it. Drop none first: a finding a
   normal report leaves out is one of the ugly here. Check for the ugly first,
   since all three audits can agree and still be wrong.
   - Good: real, and all three found it. The check works; keep it.
   - Bad: real, but only one or two found it. Find what made the others miss
     it: vague words in the check, or a weak search of the rest of the repo.
     Every line is handed out, so a file left out is never the cause.
   - Ugly: its change breaks everyday work or a rule of the repo, however many
     found it. Try the change: what might happen makes no finding wrong. Find
     the words in the rubric that let it through.
6. Report the count of each for every check, then the causes of the bad and the
   ugly, worst first, each with a real example, then ideas to make the step
   better, best first. An idea may change any part of the audit. Say which cause
   it removes, how many of the bad and ugly it would have stopped, what it
   costs, and how to know it worked. Bring only an idea that is:
   - forward facing: it stops that kind of mistake from now on, and does not
     patch one finding;
   - generic: it works in any repo and language, and names no file, tool or
     language of this one;
   - simple: it passes the questions of `rubrics/simplify.md`.
7. The user picks the changes, and says when to run three more.

## Keep this file current

- After each three audits, once the user has picked the changes and before the
  next three run, put what was learned where the next step finds it.
- A lesson about one check goes in its step's rubric.
- A lesson that holds for every step goes here. Sharpen a line that is here;
  add one only when none covers it.
- Write it forward facing and generic: no finding, file or language of the repo
  it came from.
- Commit it with the change it explains.

## What makes answers differ

- Two rules that both fit: say which one wins.
- An item that holds several questions, such as a long paragraph: split it
  until each item holds one, or an auditor misses some.
- Two answer words that both mean "not a problem": keep one. The proof says
  why it is fine.
- A part with too many answers for one agent: split the part.
- An open question, such as "does the check miss a case?": ask for one fact.
- A script guessing at meaning, such as whether a test covers a message:
  give it to the readers, or leave it out of the step.
- A check that belongs to another step: move it there.

## Checks that judge how code is built

A check that fails code for how it is built, not for what it does, finds the
same things forever. Architecture once failed every list of banned names, every
pattern run on code and every command limit held by a hook. A third of its
findings had no fix, and none showed any harm. Look for the harm instead, in
the step that can show it:

- Right Verdicts: run the repo's checks on normal good and bad code. A wrong
  answer is the finding, whichever list or pattern gave it.
- Lost Work: try the everyday commands that destroy work. One that gets
  through is the finding.

## Change a check later

Any change to a rubric, `items` or `reader-brief.md` that can change an answer
means the step it touches needs three new audits.
