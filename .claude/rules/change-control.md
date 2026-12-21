# Change Control

Edit only on the user's go.

## The Rule

- Answer a reported problem or a question, a "Right?" included, with
  findings and the proposed change in prose, then stop.
- A go is explicit ("go", "yes", "do it"); a request to implement a thing
  is the go for that thing alone.
- Keep one concern to a change and the smallest diff; hardening, a
  refactor or extra config each takes its own go.
- Before finishing, diff against `main`: a file deleted or reverted
  outside the change's scope means a stale base; stop and say so.
- Fix a finding that breaks the issue's acceptance criteria in the change.
<!-- audited: 4cc225d809cd -->
