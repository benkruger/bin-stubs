# Maintaining the Audit

How to add an area to the rubric, or change a check, so that two audits of
the same code still find the same things.

## What each file does

- `rubric.md`: the checks. Each says what gets an answer, the words allowed,
  and which fact decides.
- `items`: prints every item to answer, so no auditor chooses what to look at.
  It answers an item itself only when a script can be right every time.
- `reader-brief.md`: how an auditor reads, answers and proves it.
- `audit`: copies the code and splits it into parts, proves every line was
  read, compares two audits and counts the findings.

## Add one area at a time

1. Agree with the user what the area covers: a table of what, why and how.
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
6. Prove the area as below before starting the next one.

## Prove it

1. Stay on one commit until the area is proven.
2. Run steps 1 to 4 of the audit in `SKILL.md`, with the area's number in
   `audit prepare {number}`, so only its items are asked. Tell the agents
   nothing of other audits or of the answers expected.
3. Run them again with new agents, then
   `audit compare {first} {second}`. It prints both proofs of every item whose
   answer differs.
4. The area is proven when three audits in a row give every item the same
   answer, five random answers of each check hold up by hand, and you can name
   the harm and the fix of every finding. A finding with no harm today, or
   that would fail again once fixed, means the check is wrong: correct it and
   start again from the first audit.

## When two audits differ

- Read both proofs. The fault is in the rule, the item list or the brief, not
  in the agent.
- Fix the rule by saying which fact decides, with an example from the code.
  Fix every rule the notes call unclear in the same pass.
- Then start again from the first audit. Earlier audits no longer count.
- Every fix is generic: it settles a kind of case, for code not written yet
  too. Never write in the answer to one item.
- After three fixes, stop and take what keeps differing to the user.

## What makes answers differ

- Two rules that both fit: say which one wins.
- An item that holds several questions, such as a long paragraph: split it
  until each item holds one, or an auditor misses some.
- Two answer words that both mean "not a problem": keep one. The proof says
  why it is fine.
- A part with too many answers for one agent: split the part.
- An open question, such as "does the check miss a case?": ask for one fact.
- A script guessing at meaning, such as whether a test covers a message:
  give it to the readers, or leave it out of the area.
- A check that belongs to another area: move it there.

## Checks that judge how code is built

A check that fails code for how it is built, not for what it does, finds the
same things forever. Architecture once failed every list of banned names, every
pattern run on code and every command limit held by a hook. A third of its
findings had no fix, and none showed any harm. Look for the harm instead, in
the area that can show it:

- Right Verdicts: run the repo's checks on normal good and bad code. A wrong
  answer is the finding, whichever list or pattern gave it.
- Lost Work: try the everyday commands that destroy work. One that gets
  through is the finding.

## Change a check later

Any change to `rubric.md`, `items` or `reader-brief.md` that can change an
answer means the area it touches is proven again.
