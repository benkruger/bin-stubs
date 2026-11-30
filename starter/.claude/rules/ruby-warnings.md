# Ruby Warnings

No Ruby code turns a warning off.

## The Rule

- `ruby_silencers` parses with Ripper, under the `ruby` on the path, each
  file `is_exempt` does not name that is named as `RUBY_FILES` lists or has a
  Ruby shebang, and `tests/guards` fails as a suppression each line that sets
  `$VERBOSE`, `$-v`, `$-w` or a `Warning[…]` entry, `::Warning` and
  `X::Warning` included, to anything but a literal `true`, by `=` or an
  operator assignment; names one of those globals or entries in a multiple
  assignment or one of those globals in an `alias`; calls on `Warning` any
  method but `warn`, `[]` or `categories`; defines a method on `Warning` or
  opens `module Warning`; or names `silence_warnings` or `with_warnings`. It
  fails a file Ruby cannot parse, naming the Ruby version, bar one whose
  extension is `.spec` or `.schema`, which it skips, and fails when `ruby` is
  not installed. A one-line `=` of `nil` or `false` to one of those also
  fails the `BANNED_SUPPRESSIONS` scan `no-lint-exceptions.md` names, in any
  file. Trigger: any new or edited Ruby file.
<!-- audited: 153ad9d66960 -->
