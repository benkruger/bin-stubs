# No Comments

Code carries no comments; the code itself is the only account of what it
does.

## The Rule

- A file `comment_lines` classes holds no comment but the lines the next
  bullet allows. `tests/guards` runs `comment_lines` on
  every tracked or new text file except Markdown and the files `is_exempt`
  names, and fails each line with a comment outside a string, regex or
  heredoc: `//` or `/* */` in JavaScript, TypeScript, JSON, Rust and
  Swift, doc comments included; `/* */` in CSS; `#` in shell (read with
  shfmt's bash parser bar a zsh script), Ruby (and `=begin`), Python, the
  code cells of a Jupyter notebook, TOML, YAML, `.gitignore`, `.gitattributes`,
  `.shellcheckrc` and `shellcheckrc`; Ruby also by every other name
  RuboCop reads by default, in `RUBY_FILES`. Any other file is classed by a
  Ruby, Python or shell shebang, and one with none is not scanned; a shell
  script with a `#` past its shebang that shfmt cannot parse, or a notebook
  that is not JSON with a `cells` array, fails, naming the file. Trigger:
  any new or edited code file.
- Only a line a tool reads stays: a line-1 shebang, a Ruby magic comment
  with a value Ruby accepts in the file's leading comment block, the
  shellcheck line `script-standards.md` allows and line 1
  `// swift-tools-version:` of a `Package.swift`. A lint rule only a
  comment can satisfy is handled as `no-lint-exceptions.md` states.
  `tests/guards` fails any other comment line in a file `comment_lines`
  classes. Trigger: any new or edited code file.
<!-- audited: a6dc3ea3e4b4 -->
