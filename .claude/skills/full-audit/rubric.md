# Audit Rubric

The rubric is the whole audit: every check below is answered for every item,
and nothing outside it is a finding. `items` in this folder prints every item,
so no auditor chooses what to look at, and each check's rules say which fact
decides the answer, so the same code gets the same answers.

A check fails only what is wrong today and can be fixed. Wrong today means it
does harm in this code, or in normal code of a repo that uses it; "it might
break someday" is not a finding. Fixed means the next audit passes it. Each
check says both in its `Wrong today` and `Fix` lines.

- Every file is read in full.
- Answer with one of the check's words, nothing else, and give the file and
  line that decide it.
- Answer what the code does, not whether it is a good idea.
- When two rules of a check seem to fit, the first one listed decides.
- An item with no answer leaves the audit unfinished.

The areas are Architecture, Security, Simplicity, Test Coverage, Linting,
Right Verdicts, Lost Work, True Docs and messages, Same in Every Language and
Speed.
Only Architecture is written.

## 1. Architecture

### 1.1 Each behavior has one home

- Wrong today: one fix has to be made in every copy, and the copy that is
  missed stays broken.
- Fix: move the block into one shared file that both load, or have a test
  compare the two whole files.
- Items: each pair of copied blocks of ten lines or more that `jscpd` finds.
- `pass`: a test compares the two whole files, or both with the same third
  file, and fails when they differ. Name the test and the line that lists
  them.
- `pass`: every line of the block only starts the script, which it must do
  before it can share anything: a shebang, a `set`, finding the script's or
  the app's folder, a `cd` into it, a variable set to a plain value, a
  `shellcheck source=` line, a `.` that loads a shared file, or a blank line.
- `fail`: every other case, two blocks in one file included.

### 1.2 A promise has a check, and the check has a test

- Wrong today: nobody can tell whether the promise is kept, and `bin/ci` stays
  green when it stops being kept.
- Fix: add the missing test, or cut the promise.
- Items: each sentence, cut at a semicolon too, of a paragraph or list entry
  in the README, a `CLAUDE.md` or a rule that says fails, refuses, never,
  every, any, only or always. A bold lead-in is a heading, not an item. Read
  the whole paragraph to learn what "it", "they" or "the rest" means. Error
  messages are not items: True Docs and messages covers them.
- Judge the sentence's main verbs, those joined by "and", "or" or "but"
  included. A verb inside a phrase that only describes a thing, as in "a check
  that fails on its date" or "a check `bin/ci` runs", is not one.
- A main verb is a statement when a script, a check, a hook, a test or a tool
  does it, or a settings or ignore file that denies or ignores. The sentence
  names the doer, calls it "it" or "they", or leaves it out of a passive, as
  in "every sentinel is deleted". These are statements too: "an app passes X",
  "X fails the gate", "X runs on every `bin/ci`", "specs run only under X",
  "commits go only through X", "every tool runs through X", "X is the only way
  to commit", what a check counts, which files a tool covers, and a script's
  act named as a thing, "a `bin/ci` skip stands only on Y".
- These are no statement: an order to the reader; how code, a file, a test, a
  suite, a rule, an app, a repo or a language is, stays or should be, or what
  it has, holds, needs, gets or covers, though another sentence names the
  check that holds it; how a tool is set up, which is what its config has,
  sets, raises, lowers or leaves out, or that it takes none; the same said of
  a script's quality, as "is never flaky"; what a skill, an agent, Claude or a
  session does; a bare name of a tool with no verb; a definition or a reason.
  What an app or a suite does is none either, as in "the suite touches only
  what it made", unless a check passes, fails or times it.
- Judge what is said to happen, not the name given to the doer: a wrong name
  belongs to True Docs and messages.
- Count a verb once, however many names it lists; one test of one of them is
  enough. A second subject with a condition of its own, as in "and neither is
  Y when Z", is a second statement. A broad word such as `every` or "the rest"
  adds nothing, and a check that fails the opposite of a statement is the same
  statement.
- `pass`: the sentence holds no statement, and the proof says so; or, for each
  statement, a test sets it up and fails when it does not happen, by running
  the script or the function in it that decides. A rule of one language
  needs a test that runs for that language. When the doer is itself a test or
  the twins, the test that does what the statement says is enough; it needs no
  test of its own. A verb for what a message says or
  points to is held by a test that looks for any words of that message. The
  proof names one test line for each statement, in order.
- `fail`: some statement has no such test. Name the first one.
- Search `test/` for the test that sets each thing up, then read it. Do not
  hunt for a case the check misses, or for an exception the block leaves out:
  True Docs and messages covers those.

### 1.3 Every part is used

- Wrong today: the function does nothing, yet everyone reads it, tests it and
  keeps it working.
- Fix: delete it, call it where a check lost it, or move one only the tests
  call into the tests.
- Items: each bash function and Perl sub, answered by `items`: `fail` when no
  other line calls it. A test's own function may be called by the tests; any
  other must be called by a script that ships. A name put together at run time
  from its first part, such as `"check_$1"`, is a call. A function in a file a
  test writes out, or one made by `eval`, is not an item.
