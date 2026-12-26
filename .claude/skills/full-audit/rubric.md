# Audit Rubric

The rubric is the whole audit: every check below is answered for every item,
and nothing outside it is a finding. `items` in this folder prints every item,
so no auditor chooses what to look at, and each check's rules say which fact
decides the answer, so the same code gets the same answers.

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

- Items: each pair of copied blocks of ten lines or more that `jscpd` finds.
- `pass`: a test compares the two whole files, or both with the same third
  file, and fails when they differ. Name the test and the line that lists
  them.
- `fail`: every other case, two blocks in one file included.

### 1.2 A check asks the tool, not the text

- Items: each script that ships. Judge only the lines in the file itself, not
  what a script it calls does.
- `text`: some line runs a pattern, a string function or a hand-written lexer
  (`grep`, `rg`, `git grep`, `sed`, `awk`, `=~`, `case`, a regex) on code or
  config in a language with a real parser: bash, css, javascript, json, perl,
  python, ruby, swift, toml, typescript, xml or yaml. JSX is javascript; TSX
  and Svelte are typescript. Name the first such line. These count:
  - this repo's own scripts, such as a `sed` that reads a value out of
    `tests/guards`, and a file the script edits by pattern;
  - a command, or any string that is itself code, even when a parser handed
    it over: a hook's command, a script in `package.json`, a command line
    held in another language's string;
  - a search of every file in a repo, for a pattern the script wrote.
- `none`: every other file. These do not count:
  - a pattern on a path, an option, an environment variable or a date;
  - a pattern on what a tool or a parser printed, or on one word of a command
    or a script that some code, this repo's own included, had split;
  - a look at a file's first line to learn its language, or at the whole file
    to tell text from binary;
  - a call to another script's function, even one that lexes;
  - a file in another format: Rust, SQL, Markdown and its frontmatter, HTML,
    SCSS, Less, ini, make, a Dockerfile, or a bare version file such as
    `.nvmrc`, though not one written in a language listed above;
  - a log, a copy or any other file the scripts wrote themselves;
  - a file read whole to hash, copy or print it;
  - a search whose pattern the caller types.
- `text` is a failure.

### 1.3 A check allows known good, not bans known bad

- Items: the named lists `items` prints, and no other: names, patterns or
  options.
- Look at every use of the list, in any script. Judge a pattern by what a
  match of the whole pattern leads to, whatever it holds inside.
- `ban`: some use refuses, fails or reports a listed thing for being named,
  called plainly, written or overridden, with no more asked of it, though
  `--help` or `--version` may pass. A listed setting, option, variable or
  attribute that is refused for being set, or for the value it is set to, is
  `ban` too. A command refused wherever the check looks is `ban`, whichever
  files that check reads.
- `fine`: every other list.
  - It says what is allowed: a thing is refused because the list lacks it, or
    a listed thing is let off. A value refused with or without the list is not
    the list's doing.
  - It holds commands, calls, classes, modules, tools or files that are
    refused only for an option, argument or block they were given, how they
    are used, their path or that of the file holding them, or what is inside
    them: editors refused only with `-i`, test runners refused only with a
    time limit.
  - It says how to read a command, which files to look at, what must be
    present, what to try or what a message says, or it holds one value.
- `ban` is a failure.

### 1.4 A limit is held where the act happens

- Items: each act the settings deny or the command hook refuses. `items`
  answers `reader` for a refusal that says the hook cannot read the command.
- The act is what the pattern or the message names first.
- `pass`: something other than reading the command's text stops that act in the
  shipped files: a git hook in `.githooks`, a database role, a file
  permission, or the script itself refusing. Name its line.
- `fail`: every other case.

### 1.5 A promise has a check, and the check has a test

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

### 1.6 Every part is used

- Items: each bash function and Perl sub, answered by `items`: `fail` when no
  other line calls it. A test's own function may be called by the tests; any
  other must be called by a script that ships. A name put together at run time
  from its first part, such as `"check_$1"`, is a call. A function in a file a
  test writes out, or one made by `eval`, is not an item.

### 1.7 Parts depend one way

- Items: each script in `bin/` and `tests/`, answered by `items`: `fail` when
  a shared script names one language, or a language's script names another's
  folder. A helper named for a language, such as `python.sh`, is that
  language's. `bin/lib/apps.sh`, the table of languages, is the one shared
  file that may. `shell` counts only as the name of that language, not as a
  word for bash code or its syntax.
