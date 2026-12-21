---
paths:
  - "**/{app,src,lib}/**"
---
# Error Fixes

Fix an error where its bad request came from; the app never crashes on
one.

## The Rule

- Missing or bad data from a user: save nothing, make up no value, and
  send the user back to their page with a message saying what to fix.
- A one-off limit error, as a value longer than its column allows: handle
  it and tell the user what happened.
- A request our own pages did not send, as a scanner's or a forged
  header: refuse it with a plain error answer, and report it to no error
  tracker.
- A bad request from our own page: change the page or the action it calls
  so the request stops, before handling the symptom.
<!-- audited: 5e8a235dedf1 -->
