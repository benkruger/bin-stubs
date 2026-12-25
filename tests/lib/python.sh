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
    text = lines[0].split()[0] if lines else ""
    version = ".".join(map(str, sys.version_info[:3]))
    bare = text[len("cpython-"):] if text.startswith("cpython-") else text
    if version == bare or version.startswith(bare + "."):
        return f"picked by {pin}"
    return f"though {pin} pins {text}"

SKIPS = ("pytest.mark.skip", "pytest.mark.skipif", "pytest.mark.xfail", "pytest.skip", "pytest.xfail",
         "pytest.importorskip", "pytest.Skipped", "pytest.XFailed", "unittest.skip", "unittest.skipIf",
         "unittest.skipUnless", "unittest.expectedFailure", "unittest.SkipTest")
BARE = {"skip", "skipIf", "skipUnless", "expectedFailure"}
CANON = (("_pytest.mark.structures.MARK_GEN", "pytest.mark"), ("_pytest.mark.MARK_GEN", "pytest.mark"),
         ("_pytest.outcomes", "pytest"), ("_pytest.skipping", "pytest"), ("_pytest", "pytest"),
         ("unittest.case", "unittest"))


def canon(name):
    for prefix, short in CANON:
        if name == prefix or name.startswith(prefix + "."):
            return short + name[len(prefix):]
    return name


def qual(node, names):
    if isinstance(node, ast.Name):
        return names.get(node.id, "pytest.mark" if node.id == "mark" else node.id)
    if isinstance(node, ast.Attribute):
        base = qual(node.value, names)
        return base + "." + node.attr if base else None
    return None


def root(node):
    while isinstance(node, ast.Attribute):
        node = node.value
    return node.id if isinstance(node, ast.Name) else None


def bind(names, local, full):
    if names.get(local) == full:
        return False
    names[local] = full
    return True


def resolve(tree):
    names = {}
    for _ in range(16):
        changed = False
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    top = alias.name.split(".")[0]
                    changed |= bind(names, alias.asname or top, alias.name if alias.asname else top)
            elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
                for alias in node.names:
                    if alias.name != "*":
                        changed |= bind(names, alias.asname or alias.name, node.module + "." + alias.name)
            elif isinstance(node, (ast.Assign, ast.AnnAssign)) and node.value is not None:
                full = canon(qual(node.value, names) or "")
                if full.split(".")[0] not in ("pytest", "unittest"):
                    continue
                targets = node.targets if isinstance(node, ast.Assign) else [node.target]
                for target in targets:
                    if isinstance(target, ast.Name) and root(node.value) != target.id:
                        changed |= bind(names, target.id, full)
        if not changed:
            return names
    return names


def plain(call):
    if len(call.args) + len(call.keywords) != 1:
        return False
    node = call.args[0] if call.args else call.keywords[0].value if call.keywords[0].arg == "timeout" else None
    value = getattr(node, "value", None)
    return (type(value) is int or (type(value) is float and math.isfinite(value))) and value > 0


def group_reach(parents, param):
    up = parents.get(param)
    while isinstance(up, (ast.List, ast.Tuple)):
        up = parents.get(up)
    if isinstance(up, ast.keyword):
        if up.arg == "params":
            return True
        up = parents.get(up)
    if not isinstance(up, ast.Call):
        return False
    owner = parents.get(up)
    while isinstance(owner, (ast.List, ast.Tuple)):
        owner = parents.get(owner)
    if isinstance(owner, ast.ClassDef):
        return up in owner.decorator_list
    return isinstance(owner, (ast.Assign, ast.AnnAssign))


FUNCTIONS = (ast.FunctionDef, ast.AsyncFunctionDef)
RESULTS = {"outcome", "exitstatus", "testsfailed"}


def parsed(path):
    with open(path, "rb") as handle:
        source = handle.read()
    with warnings.catch_warnings(record=True):
        return ast.parse(source, path)


def functions_in(tree):
    functions = {}
    for node in ast.walk(tree):
        if isinstance(node, FUNCTIONS):
            functions.setdefault(node.name, []).append(node)
    return functions


def imported(tree, path):
    helpers, modules = {}, {}
    folders = [os.path.dirname(path)]
    while folders[-1]:
        folders.append(os.path.dirname(folders[-1]))

    def source(near, name):
        tries = [os.path.join(folder, *name.split(".")) + ".py" for folder in near]
        file = next(filter(os.path.isfile, tries), "")
        return file if re.search(r"(?:^|/)(?:tests?/|conftest\.py$|test_[^/]*$|[^/]*_test\.py$)", file) else None

    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            modules.update({alias.asname or alias.name: source(folders, alias.name) for alias in node.names})
        elif isinstance(node, ast.ImportFrom):
            near = folders[node.level - 1:node.level] if node.level else folders
            file = source(near, node.module) if node.module else None
            for alias in node.names:
                if file:
                    helpers[alias.asname or alias.name] = (file, alias.name)
                else:
                    modules[alias.asname or alias.name] = source(near, ".".join(filter(None, (node.module, alias.name))))
    return helpers, modules


def helper_functions(helper, read):
    file, name = helper
    if file not in read:
        try:
            tree = parsed(file)
        except (SyntaxError, ValueError):
            return []
        read[file] = (functions_in(tree), *imported(tree, file))
    return [(file, node) for node in read[file][0].get(name, [])]


def hook_nodes(tree, path):
    functions = functions_in(tree)
    todo = [(path, node) for name, nodes in functions.items() if name.startswith("pytest_") for node in nodes]
    read = {path: (functions, *(imported(tree, path) if todo else ({}, {})))}
    seen = set()
    while todo:
        file, function = todo.pop()
        if function in seen:
            continue
        seen.add(function)
        functions, helpers, modules = read[file]
        given = {node.arg for node in ast.walk(function) if isinstance(node, ast.arg)}
        for node in ast.walk(function):
            if function.name.startswith("pytest_") or root(node) in given:
                yield file, node
            if isinstance(node, ast.Call):
                called = node.func
                name = called.id if isinstance(called, ast.Name) else called.attr if root(called) in ("self", "cls") else None
                todo += [(file, one) for one in functions.get(name, [])]
                if isinstance(called, ast.Name) and name in helpers and name not in functions:
                    todo += helper_functions(helpers[name], read)
                module, _, member = (qual(called, {}) or "").rpartition(".")
                if modules.get(module) and root(called) not in given:
                    todo += helper_functions((modules[module], member), read)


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


def changed_results(tree, parents, path):
    for file, node in hook_nodes(tree, path):
        if isinstance(node, ast.Attribute) and isinstance(node.ctx, ast.Store):
            holder = node.value
            own = isinstance(holder, ast.Name) and holder.id in ("self", "cls")
            if (node.attr in RESULTS and not own) or (isinstance(holder, ast.Attribute) and holder.attr == "option"):
                yield file, node.lineno
    for node in ast.walk(tree):
        if getattr(node, "id", getattr(node, "attr", None)) != "__test__" or not isinstance(node.ctx, ast.Store):
            continue
        up = parents.get(node)
        if isinstance(up, (ast.Assign, ast.AnnAssign)) and (up.value is None or getattr(up.value, "value", None) is True):
            continue
        while isinstance(node, ast.Name) and isinstance(up, ast.AST) and not isinstance(up, (*FUNCTIONS, ast.ClassDef, ast.Module)):
            up = parents.get(up)
        if not (isinstance(node, ast.Name) and isinstance(up, FUNCTIONS)):
            yield path, node.lineno


said = set()


def scan(path):
    try:
        tree = parsed(path)
    except (SyntaxError, ValueError) as error:
        version = ".".join(map(str, sys.version_info[:3]))
        line = getattr(error, "lineno", None) or 1
        print(f"error {path}:{line}: Python {version} ({pin_note(path)}) cannot parse it ({getattr(error, 'msg', error)})")
        return
    names = resolve(tree)
    parents = {child: node for node in ast.walk(tree) for child in ast.iter_child_nodes(node)}
    changed = set(changed_results(tree, parents, path))
    found = {("skip", line) for file, line in changed if file == path}
    for node in ast.walk(tree):
        if "bin" in path.split("/")[:-1]:
            found |= {("limit", line) for words in commands(node, parents) for line in raised_limits(words)}
        if isinstance(node, (ast.Name, ast.Attribute)):
            full = canon(qual(node, names) or "")
            if any(full == skip or full.startswith(skip + ".") for skip in SKIPS):
                found.add(("skip", node.lineno))
            if isinstance(node, ast.Attribute) and node.attr == "skipTest":
                found.add(("skip", node.lineno))
            if isinstance(node, ast.Name) and node.id in ("collect_ignore", "collect_ignore_glob", "SkipTest"):
                found.add(("skip", node.lineno))
            if full == "pytest.mark.timeout":
                call = parents.get(node)
                kept = False
                if isinstance(call, ast.Call) and call.func is node and plain(call):
                    above = parents.get(call)
                    if isinstance(above, FUNCTIONS):
                        kept = call in above.decorator_list
                    elif isinstance(above, (ast.List, ast.Tuple)):
                        above = parents.get(above)
                    if isinstance(above, ast.keyword) and above.arg == "marks":
                        kept = not group_reach(parents, parents.get(above))
                if not kept:
                    found.add(("limit", node.lineno))
        if isinstance(node, (*FUNCTIONS, ast.ClassDef)):
            for decorator in node.decorator_list:
                target = decorator.func if isinstance(decorator, ast.Call) else decorator
                if isinstance(target, ast.Name) and target.id in BARE and target.id not in names:
                    found.add(("skip", decorator.lineno))
    hits = [(path, line, kind) for kind, line in found] + [(file, line, "skip") for file, line in changed]
    for file, line, kind in sorted(set(hits) - said):
        print(f"{kind} {file}:{line}")
    said.update(hits)


for path in sys.argv[1:]:
    scan(path)
PY
}
