# JS Test Marks

A JS test stays unmarked in its name, options, context and fixtures.

## The Rule

- `js_test_calls` reads every JS and TS file, `.cjs` to `.tsx`, with strings,
  regex literals, template text and, in `.jsx` and `.tsx`, JSX text blanked, a
  generic opening `<T>(…) =>`, or `<T` or `<const T` then `,`, `=` or `extends`,
  not read as JSX. A test object is `test`, `it`, `describe`, `suite`, a name
  imported as one or a name set to an `extend`, `override` or `scoped` chain on
  one. A call is a test object with members only from `$members` and type
  arguments allowed, or a hook `$hooks` names, either one opening with or
  without `t.`, `c.`, `ctx.`, `context.` or a callback's first parameter, bar a
  `.for` or `.each` callback's, and never with a `.` right before it.
  `tests/guards` fails as a test that does not run a call with a `skip`, `only`,
  `todo`, `skipIf`, `runIf`, `fails`, `failing`, `fixme` or `fail` member, and:
  - in an object passed to a call, a `skip`, `only`, `todo` or `fails` key
    not set to `false`; an `annotation` not set to an object or array, or
    holding a `type` of `skip`, `fixme`, `fail` or anything but a string;
    a spread unless the call ends in `.use` or `.step`;
  - in a test call not ending in `.use` or `.step`, an argument between
    the first and the callback that is neither an object nor a lone run
    of word characters, `$` and dots;
  - on the callback's first parameter, those first seven members read or
    destructured or a write to `task.fails` or `task.mode`; on its second,
    those, `fixme`, `fail` and a write to `expectedStatus`, as on `info()`
    of a test object and, anywhere, on a name typed `TestInfo`,
    `TestStepInfo`, `TestContext` or `TaskContext`, bare or after `this.`.

  A callback is the first argument that is a function literal or declared
  function; `.for` and `.each` read their second argument list, where only
  a `.for` callback's second parameter reads, as a second. A fixture is a
  function entry of an object, literal or declared, or a function, passed
  to `extend`, `override`, `scoped` or `use` on anything; its first and
  third parameters read as a callback's first and second. Each is followed
  through a name or member set to it (in the callback for a `const`, `let`
  or `var`), an `as` cast, a destructured `task`, `...rest`, `arguments[n]`
  and a declared function's parameter it is passed to. Trigger: any new or
  edited JS or TS file.
<!-- audited: 79aee1994a0d -->
