# Simplify

Code is simple when every part of it is needed and does its job the short way.

- Ask each item's question of the whole file, and list every finding.
- Never cut an everyday case, security, anything that stops lost work, or the
  one check of outside input where it comes in.
- Tests are code too.
- No proof, no finding.
- Report one problem once, under its cause.

## How to answer

- Answer `pass` when a question finds nothing in the file.
- Otherwise write one line per finding: the item's id, `fail`, the proof, the
  line of the file it is on, and the change to make.
- The proof is what the question asks for, and names each file and line it
  rests on.

## 2. Simplify

### 2.1 What can we delete or shorten, with everything still working?

- Wrong today: everyone reads, tests and maintains code that does nothing for
  them.
- Fix: delete it and its tests, or write the shorter code.
- Finding: nothing uses it, nobody asked for it, or shorter code does the same.
  Shorter means less custom code to understand and maintain, with the right
  results. A little slower is fine: Speed is its own step.
- Proof: the search of the whole repo that found nothing using it; or that no
  README, rule or doc asks for it; or the shorter code, written out.

### 2.2 What edge cases can we remove?

- Wrong today: code for a case nobody hits hides the code that matters.
- Fix: delete the code for the case and its test. It comes back when someone
  hits the case.
- Finding: the case could happen, but nobody can show it happening.
- Proof: the case, and each place that was searched for it happening.

### 2.3 What guard checks can we remove?

- Wrong today: the guard hides the bug that would make the value wrong, and
  every reader wonders when it is.
- Fix: delete the guard, and let a wrong value fail.
- Finding: it checks, defaults or rescues a value that must be there. An
  optional field left blank is normal, not a guard.
- Proof: the line that makes the value.

### 2.4 Has something been built that already existed?

- Wrong today: our own version can be wrong where the existing one is right,
  and we have to keep it working.
- Fix: use what exists, and delete ours.
- Finding: the language, an installed tool or our own code already does it.
- Proof: the exact call that replaces it.

### 2.5 Does the code repeat itself?

- Wrong today: a change to one place leaves the other wrong.
- Fix: keep one, and have everything use it.
- Finding: the same code, or the same job, is in two places.
- Proof: both places.
- An item that says `copied in` is a copy a tool found. Answer it on its own
  line, and leave it out of the answer for the whole file. It is a finding
  unless the shared version, written out in the proof, is no shorter.

### 2.6 Is it a hack instead of a root-cause fix?

- Wrong today: the bug is still there, now hidden.
- Fix: correct the line that causes it, and delete the code around it.
- Finding: it hides a bad result our own code makes.
- Proof: the line that causes the bad result.
