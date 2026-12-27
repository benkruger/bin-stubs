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

The areas are Architecture, Simplicity, Test Coverage, Linting, Right
Verdicts, Lost Work, True Docs and messages, Same in Every Language, Speed and
Security.
Only Architecture and Simplicity are written.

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

## 2. Simplicity

### What is normal

A case is normal when one of these facts holds. The proof names which one, and
where. The first that holds decides:

1. The README says the repo supports it, naming the case itself, not only the
   feature it belongs to.
2. A file in this repo sets it off, or a file that a supported tool's own
   command for starting a new app writes, or it is what a supported tool does
   with no settings, as pytest reading both `test_x.py` and `x_test.py`. Name
   the file or the tool.
3. An everyday act sets it off. Say which one:
   - edit, add, rename or delete a source, a test, a rule or a page;
   - save a source that does not parse yet, or a test that fails or is skipped;
   - commit, start, merge or clean up a branch;
   - run a script again, stop a run, or run two at once;
   - leave out or mistype a script's argument;
   - name one file or one test to run, the way its tool names it;
   - lose the network, or miss a tool, a package or a file the scripts need;
   - run on another computer, a Mac or Linux, or in a CI service.

Anything else is rare. A test that sets a case up does not make it normal, and
neither does a message or a rule that mentions it. These are always rare
unless the first two facts hold:

- a second spelling of something normal: `.mts` for `.ts`, an option joined to
  its value, a quoted key, a `--` before the files, a command run through
  another command;
- a feature a tool's new app leaves off, as Cargo features;
- a settings file, a manifest or a lockfile broken by hand;
- a name with a space or an odd character;
- a symlink, a detached HEAD, a folder outside git, a shell other than bash;
- an empty file, or a list that is empty though the repo always fills it;
- a computer with fewer than four cores;
- a case the code's own earlier lines, or its only callers, already rule out.

### 2.1 Every option is used

- Wrong today: nobody passes it, yet everyone reads it, tests it and keeps it
  working.
- Fix: delete it and its tests.
- Items: each option a script looks for in a `case` or a comparison, and each
  setting it takes from the environment with a fallback, listed once, where it
  is first read. A line that lists several is one item.
- `pass`: it is another tool's own option or setting, which the script only
  reads or hands on, as `NODE_OPTIONS`, `HOME` or pytest's `-k`.
- `pass`: a script, a hook, a skill or a git hook of this repo passes it or
  sets it. Name the line. Handing on what a person typed does not count. A
  test does not count either, except one that shrinks a limit with it.
- `pass`: the README says when a person would use it. Saying only what it does
  is not enough.
- `fail`: every other case. When a line lists several, one that nothing uses
  fails it; name it.

### 2.2 Code and tests serve normal cases

- Wrong today: code for a case nobody hits slows `bin/ci`, and hides the code
  that matters.
- Fix: delete the branch and its test.
- Items: up to eight branches of one function, by line, in every script and
  hook outside `test/`; and each test, a function named `test_*`, `section_*`
  or `*_section`. A branch is an `if`, a `case` choice, or an `&&` or `||`.
- For branches, take each line listed in turn, with the lines its condition
  goes on to. Ask what sets off the less usual side of it, and whether that
  case is normal.
- These lines have no case and pass: one that only joins two commands, one
  that guards against `set -e`, and one that stops or hands on the failure
  when a command or a scan fails, with its own message or without.
- A line passes too when, without it, a script would hang or lose work, or good
  code written the way a supported tool's own docs show would fail. The proof
  names the docs' page, or what is lost.
- For a test, take each thing it sets up in turn, and ask the same.
- A pattern or a list counts too: when one of its choices serves only a rare
  case, that case is rare.
- `fail`: at least one case is rare. Name the line and the case of each one.
- `pass`: every case is normal. Name the one nearest to rare, and its fact.

### 2.3 An installed tool does the reading

- Wrong today: our own reader can be wrong where the tool is right, and we
  have to keep it working.
- Fix: use the tool.
- Items: each Perl file, and each Perl, Node, Ruby, Python or awk program of
  more than one line inside a script, in every script and hook outside
  `test/`.
- Installed means named in the README's list of what a repo needs, in
  `CLAUDE.md`, or in the lockfile every app of that language has.
- `pass`: it does not read code or config: it reads our own output, a list of
  paths, a hash, a table or the process list.
- `pass`: it already gets its answer from the language's own parser or the
  tool's own output, and only picks from it.
- `fail`: the program works out itself, with patterns or character by
  character, what the text of code or config means, and an installed tool, or
  a parser that comes with an installed language, works that out for every
  normal case. The proof gives the lines of our own reading, and the exact
  command or the parser's call that replaces them.
- `pass`: every other case. The proof names the closest tool and the normal
  case it misses.

### 2.4 A function does something

- Wrong today: a reader follows one more name and learns nothing.
- Fix: call the inner function and delete this one.
- Items: each bash function and Perl sub, answered by `items`: `fail` when its
  whole body is one call of another function of this repo, with no arguments
  or with the same ones in the same order. One that several files each define,
  or whose name is put together at run time, passes: its caller needs the
  name.

### 2.5 Each thing is refused in one place

- Wrong today: two places refuse the same thing, so a change to one leaves
  them disagreeing.
- Fix: keep the place that refuses more, and delete the other.
- Items: each line in the guards, the hooks and the scripts that calls `fail`,
  `die`, `stop`, `refuse`, `block` or `error_text` with what it refuses, or
  prints a message to standard error; and each entry the settings deny.
- `pass`: it refuses nothing a person or an app did: it says how to use the
  script, prints the message for what an earlier line refused, passes on
  another tool's or step's output or failure, or says a tool or a file could
  not be read.
- `pass`: it refuses only rare cases. 2.2 covers those.
- `pass`: the settings and the hook both refuse one git command. The settings
  are the second lock on commands that lose work.
- `fail`: another line, in any file, refuses every normal case this one does,
  and both see the same command or the same file. Name that line. When each of
  the two refuses all the other's normal cases, only the one that refuses
  fewer forms in all fails; when they are the same there too, both fail.
- `pass`: every other case. A line that runs before the other and saves a long
  run, or a merge half done, is still a second place. Two languages' own
  scripts see different apps, so they are not two places. Neither are two
  lines of one function that refuse different forms of one thing. A line that
  catches one normal case no other line does passes; the proof names the case.
- Search the guards, the hooks, the settings and the scripts for what the line
  refuses, then read each place found.

### 2.6 A language's code is in its folder

- Wrong today: a change to one language is made in a file every language
  loads, so it can break the others.
- Fix: move it to that language's `bin/_<language>/` folder, or what the
  JavaScript, TypeScript and Svelte scripts share to a file only they load.
- Items: each line that names a language in small letters, in a file of `bin/`
  outside the languages' own folders.
- `pass`: the line works out which language an app is, or which languages a
  repo has, or what a repo holds before its language is known.
- `pass`: only the scripts of one language, or of the JavaScript, TypeScript
  and Svelte family, load the file. Name a line that loads it.
- `pass`: the name is not the choice of a language: it is a package, a
  program, a variable that holds a program's path, or a word in a message the
  script prints.
- `fail`: every other case: a list, a pattern, a choice or a function kept for
  one language, or a call of it by name, which that language's folder could
  hold.
