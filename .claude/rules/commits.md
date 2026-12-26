# Commits

A commit's first line is for people; its `tl;dr` is for whoever digs through
git history. `bin/commit` refuses any other shape.

## The Rule

- Open with one short, plain sentence that says what is better now and ends
  with a period.
- Then a blank line, `tl;dr` and a blank line.
- Say why the change was needed and what it does, in a short paragraph.
- End with a line for each file or folder: `- path: What changed in it.`
- Leave git's own user as the only author.
- Commit each fix alone with `bin/commit --no-push <branch>`, the message
  on its standard input; edit nothing while it runs.
- Land with `bin/complete <branch>`, its message likewise, then return to
  the repo root.
<!-- audited: e8e43171f22c -->
