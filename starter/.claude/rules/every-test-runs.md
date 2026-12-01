# Every Test Runs

Every test runs on every `bin/ci` and passes; a test that cannot pass is
fixed or deleted in the change that finds it.

## The Rule

- Never mark a test skipped, focused, todo or expected to fail, by any
  runner's call, option, trait or fixture, or a mark under any import name.
- Never leave a test or test target out of the run with a runner setting,
  hook, config key or command-line option.
- `tests/guards` fails each one.
<!-- audited: 89694d3430b3 -->
