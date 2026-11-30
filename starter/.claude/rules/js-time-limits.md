# JS Time Limits

A JS test runs on its runner's default time limit; only a test's own call or
callback may give it a plain number of its own.

## The Rule

- In a JS or TS file, `js_test_calls` fails a `timeout` key, shorthand or
  computed, in an object passed to a call or hook `js-test-marks.md` names, bar
  `extend`, `override` or `scoped`, unless set to a positive plain number
  outside a chain naming `describe`, `suite` or a name imported as one (a
  group), and an `annotation` of type `slow`. It fails a `slow` call on a test
  object and, on each name that rule reads as a callback's second parameter, a
  `slow` or `setTimeout` read or destructured, bar a `setTimeout` call given a
  positive plain number in a test's own callback, declared before or after the
  test; and such a call on a test object under the same bar. It fails a hook's
  argument after its callback unless it is an object or a positive plain number
  outside a group, and in a test call not ending in `.use` or `.step`, an
  argument between the first and the callback that is a lone run of word
  characters, `$` and dots, a plain number included, and a third argument unless
  it is a function, an object, a positive plain number outside a group, or such
  a lone run after a second argument that is not the callback. Trigger: any new
  or edited JS or TS file.
<!-- audited: 04216192131c -->
