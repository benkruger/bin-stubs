---
paths:
  - "**/{app,src,lib}/**"
---
# Error Fixes

Fix an error where it starts; the app never crashes on a bad request.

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
- Catch an error only where something can be done about it.
- Retry only what can clear by itself, waiting longer each time.
<!-- audited: 709075d67b5a -->
