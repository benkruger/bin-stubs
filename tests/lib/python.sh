#!/usr/bin/env bash

python_marks() {
  local dir="$1" python pin text=""
  shift
  if ! command -v uv >/dev/null 2>&1; then
    python="$(command -v python3)"
  elif ! python="$(uv python find --directory "./$dir" 2>/dev/null)" || [ ! -x "$python" ]; then
    pin="$dir/.python-version"
    pin="${pin#./}"
    if [ -f "$pin" ]; then
      read -r text <"$pin" || true
      echo "error $pin: no installed Python matches $text; install it with: uv python install $text"
    else
      echo "error uv python find found no Python; install one with: uv python install"
    fi
    return 0
  fi
  "$python" -I - "$@" <<'PY'
import ast
import json
import math
import os
import re
import shlex
import sys
import warnings


def pin_note(path):
    folder = os.path.dirname(path)
    while True:
        pin = os.path.join(folder, ".python-version")
        if os.path.isfile(pin):
            break
        if not folder:
            return "no .python-version in this repo"
        folder = os.path.dirname(folder)
    with open(pin, encoding="utf-8") as handle:
        lines = [line.strip() for line in handle if line.strip() and not line.lstrip().startswith("#")]
    text = " ".join(lines).split(" ")[0]
    version = ".".join(map(str, sys.version_info[:3]))
    bare = text.replace("cpython-", "")
    if version == bare or version.startswith(bare + "."):
        return f"picked by {pin}"
    return f"though {pin} pins {text}"

SKIPS = ("pytest.mark.skip", "pytest.mark.skipif", "pytest.mark.xfail", "pytest.skip", "pytest.xfail",
         "pytest.importorskip", "pytest.Skipped", "pytest.XFailed", "unittest.skip", "unittest.skipIf",
         "unittest.skipUnless", "unittest.expectedFailure", "unittest.SkipTest")
MAGIC = re.compile(r"^(\s*)(?:!|%\w|[\w, ]+=\s*[!%]).*")


def qual(node, names):
    if isinstance(node, ast.Name):
        return names.get(node.id, "pytest.mark" if node.id == "mark" else node.id)
    if isinstance(node, ast.Attribute):
        base = qual(node.value, names)
        return base + "." + node.attr if base else None
    return None


def resolve(tree):
    names = {}
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            names.update({alias.asname: alias.name for alias in node.names if alias.asname})
        elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
            names.update({alias.asname or alias.name: f"{node.module}.{alias.name}" for alias in node.names})
    return names


def plain(call):
    if len(call.args) + len(call.keywords) != 1:
        return False
    node = call.args[0] if call.args else call.keywords[0].value if call.keywords[0].arg == "timeout" else None
    value = getattr(node, "value", None)
    return (type(value) is int or (type(value) is float and math.isfinite(value))) and value > 0


def silences(call, full):
    given = {word.arg: word.value for word in call.keywords}
    if full == "pytest.mark.filterwarnings":
        actions = call.args
    elif full in ("warnings.simplefilter", "warnings.filterwarnings"):
        actions = call.args[:1] or [given.get("action")]
    elif full == "warnings.catch_warnings":
        actions = [given["action"]] if "action" in given else []
    else:
        return full == "warnings.resetwarnings"
    return any(str(getattr(action, "value", "")).split(":")[0] != "error" for action in actions)


FUNCTIONS = (ast.FunctionDef, ast.AsyncFunctionDef)
RESULTS = {"outcome", "exitstatus", "testsfailed"}


def code_cells(text):
    at = 0
    for cell in json.loads(text).get("cells", []):
        lines = []
        for line in "".join(cell.get("source", [])).splitlines(True):
            quoted = json.dumps(line, ensure_ascii=False)[1:-1]
            at = max(at, text.find(quoted, at) + len(quoted))
            lines.append((line.rstrip("\n"), text.count("\n", 0, at) + 1))
        if cell.get("cell_type") == "code" and lines and not lines[0][0].startswith("%%"):
            yield lines


def trees(path):
    with open(path, "rb") as handle:
        source = handle.read()
    with warnings.catch_warnings(record=True):
        if not path.endswith(".ipynb"):
            yield ast.parse(source, path), None
            return
        for lines in code_cells(source.decode()):
            numbers = [number for _, number in lines]
            try:
                yield ast.parse("\n".join(MAGIC.sub(r"\1pass", line) for line, _ in lines)), numbers
            except SyntaxError as error:
                error.lineno = numbers[min(error.lineno or 1, len(numbers)) - 1]
                raise


RUNNERS = {"pytest", "py.test", "vitest", "jest", "mocha", "_mocha", "ts-mocha", "electron-mocha", "mochapack", "ava", "borp"}
TESTERS = {"playwright", "bun"}
LAUNCHERS = {"uv", "poetry", "pipenv", "pdm", "run", "npx", "bunx", "npm", "pnpm", "yarn", "dlx", "exec", "python", "python3",
             "node", "coverage", "c8", "nyc", "env", "time", "timeout", "xvfb-run", "hatch", "workspace", "sudo"}


def shell_words(text):
    lexer = shlex.shlex(text, posix=True, punctuation_chars=True)
    lexer.whitespace_split = True
    lexer.commenters = ""
    try:
        return list(lexer)
    except ValueError:
        return text.split()


def spelled(node):
    if isinstance(node, ast.JoinedStr):
        return "".join(spelled(part) or "-" for part in node.values)
    if isinstance(node, ast.BinOp):
        return spelled(node.right)
    if isinstance(node, ast.Call) and node.args and (qual(node.func, {}) or "").split(".")[-1] in ("str", "fspath", "join"):
        return spelled(node.args[-1])
    return str(node.value) if isinstance(node, ast.Constant) else ""


def listed(node):
    if isinstance(node, ast.BinOp):
        return listed(node.left) + listed(node.right)
    return node.args if isinstance(node, ast.Call) else getattr(node, "elts", [])


def commands(node, parents):
    up = parents.get(node)
    if isinstance(node, (ast.Call, ast.List, ast.Tuple, ast.BinOp)) and not isinstance(up, ast.BinOp):
        yield [(spelled(word), word.lineno) for word in listed(node) if spelled(word)]
    elif isinstance(node, (ast.Constant, ast.JoinedStr)) and not isinstance(up, (ast.Expr, ast.JoinedStr)):
        for offset, line in enumerate(spelled(node).split("\n")):
            if "--timeout" in line:
                yield [(word, node.lineno + offset) for word in shell_words(line)]


def raised_limits(words):
    leads, runs, before = True, False, ""
    for (text, line), (after, _) in zip(words, words[1:] + [("", 0)]):
        name = text.split("/")[-1].split("@")[0]
        if text and set(text) <= set(";&|()"):
            leads, runs = True, False
        elif runs:
            if text.split("=")[0] == "--timeout":
                yield line
        elif leads or text == "--":
            runs = name in RUNNERS or (name in TESTERS and after == "test")
            leads = name in LAUNCHERS | TESTERS or "=" in text or text.isdigit() or re.match("-(?!/)", text) or before[:1] == "-" or before == "workspace"
        before = text


def changed_results(tree):
    hooks = [node for node in ast.walk(tree) if isinstance(node, FUNCTIONS) and node.name.startswith("pytest_")]
    for node in (node for hook in hooks for node in ast.walk(hook)):
        if isinstance(node, ast.Attribute) and isinstance(node.ctx, ast.Store):
            holder = node.value
            own = isinstance(holder, ast.Name) and holder.id in ("self", "cls")
            if (node.attr in RESULTS and not own) or (isinstance(holder, ast.Attribute) and holder.attr == "option"):
                yield node.lineno


def marks(tree, path):
    names = resolve(tree)
    parents = {child: node for node in ast.walk(tree) for child in ast.iter_child_nodes(node)}
    found = {("skip", line) for line in changed_results(tree)}
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and silences(node, qual(node.func, names)):
            found.add(("silence", node.lineno))
        if "bin" in path.split("/")[:-1]:
            found |= {("limit", line) for words in commands(node, parents) for line in raised_limits(words)}
        if isinstance(node, (ast.Name, ast.Attribute)):
            full = qual(node, names) or ""
            if any(full == skip or full.startswith(skip + ".") for skip in SKIPS):
                found.add(("skip", node.lineno))
            if isinstance(node, ast.Attribute) and node.attr == "skipTest":
                found.add(("skip", node.lineno))
            if isinstance(node, ast.Name) and node.id in ("collect_ignore", "collect_ignore_glob", "SkipTest"):
                found.add(("skip", node.lineno))
            if full == "pytest.mark.timeout":
                call = parents.get(node)
                if not (isinstance(call, ast.Call) and plain(call) and isinstance(parents.get(call), FUNCTIONS)):
                    found.add(("limit", node.lineno))
    return found


def scan(path):
    found = set()
    try:
        for tree, numbers in trees(path):
            found |= {(numbers[line - 1] if numbers else line, kind) for kind, line in marks(tree, path)}
    except (SyntaxError, ValueError) as error:
        version = ".".join(map(str, sys.version_info[:3]))
        line = getattr(error, "lineno", None) or 1
        print(f"error {path}:{line}: Python {version} ({pin_note(path)}) cannot parse it ({getattr(error, 'msg', error)})")
    for line, kind in sorted(found):
        print(f"{kind} {path}:{line}")


for path in sys.argv[1:]:
    scan(path)
PY
}
