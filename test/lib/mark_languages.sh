#!/usr/bin/env bash
set -euo pipefail

mark_node() {
  node --expose-internals - "$1" <<'JS'
const { parse } = require("internal/deps/acorn/acorn/dist/acorn");
const code = require("node:fs").readFileSync(process.argv[2], "latin1");
const tree = parse(code, { ecmaVersion: "latest", sourceType: "module", allowAwaitOutsideFunction: true });
const define = 'globalThis.s_??=(i)=>{const h=process.env.HITS;if(h&&!s_[i]){s_[i]=1;'
  + 'process.getBuiltinModule("fs").appendFileSync(h,i+"\\n")}};';
const edits = [[0, 1, -1, "", define]];

const wrap = (node, kind, open, close) => {
  edits.push([node.start, 1, node.start - node.end, kind, open], [node.end, 0, -node.start, "", close]);
};
const arm = (node, kind) => wrap(node, kind, '(s_("%s"),', ")");
const body = (node, kind) => {
  if (node.type !== "BlockStatement") wrap(node, kind, '{s_("%s");', "}");
  else if (node.body.length > 0) edits.push([node.start + 1, 1, 0, kind, 's_("%s");']);
};
const marks = {
  FunctionDeclaration: (node) => body(node.body, "function"),
  FunctionExpression: (node) => body(node.body, "function"),
  ArrowFunctionExpression: (node) => (node.expression ? arm : body)(node.body, "function"),
  IfStatement: ({ consequent, alternate }) => {
    body(consequent, "branch");
    if (alternate && alternate.type !== "IfStatement") body(alternate, "branch");
  },
  ConditionalExpression: ({ consequent, alternate }) => [consequent, alternate].forEach((node) => arm(node, "branch")),
  CatchClause: (node) => body(node.body, "branch"),
  SwitchCase: ({ consequent: [first] }) => first && edits.push([first.start, 1, -Infinity, "case", 's_("%s");']),
};
for (const loop of ["For", "ForIn", "ForOf", "While", "DoWhile"]) marks[`${loop}Statement`] = (node) => body(node.body, "loop");

const visit = (node) => {
  marks[node.type]?.(node);
  for (const value of Object.values(node).flat()) {
    if (typeof value?.type === "string") visit(value);
  }
};
visit(tree);
edits.sort((a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2]);
for (const [at, , , kind, text] of edits) console.log([at, kind, JSON.stringify(text).slice(1, -1)].join("\t"));
JS
}

mark_ruby() {
  ruby -W0 -rprism -rjson - "$1" <<'RB'
tree = Prism.parse(File.binread(ARGV[0]).force_encoding("UTF-8"))
abort tree.errors.map(&:message).join("; ") unless tree.success?
DEFINE = '$s_||=Hash.new{|h,i|h[i]=1;File.write(ENV["HITS"],i+"\n",mode:"a") if ENV["HITS"];1};'.freeze
EDITS = [[tree.value.statements.location.start_offset, 1, -Float::INFINITY, "", DEFINE]]

def wrap(node, kind)
  from = node.location.start_offset
  to = node.location.end_offset
  EDITS.push([from, 1, from - to, kind, '($s_["%s"];'], [to, 0, -from, "", ")"])
end

def body(node, kind)
  node = node.statements if node.is_a?(Prism::BeginNode)
  EDITS << [node.location.start_offset, 1, -1e9, kind, '$s_["%s"];'] if node
end

def arm(whole, node, kind, inline)
  return unless node

  inline || whole.location.start_offset == node.location.start_offset ? wrap(node, kind) : body(node, kind)
end

def visit(node)
  case node
  when Prism::DefNode
    node.equal_loc ? wrap(node.body, "function") : body(node.body, "function")
  when Prism::BlockNode, Prism::LambdaNode
    body(node.body, "function")
  when Prism::IfNode, Prism::UnlessNode
    ternary = node.is_a?(Prism::IfNode) && node.if_keyword_loc.nil?
    last = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
    arm(node, node.statements, "branch", ternary)
    arm(node, last.statements, "branch", ternary) if last.is_a?(Prism::ElseNode)
  when Prism::RescueNode then body(node.statements, "branch")
  when Prism::CaseNode, Prism::CaseMatchNode then body(node.else_clause&.statements, "case")
  when Prism::WhenNode, Prism::InNode then body(node.statements, "case")
  when Prism::WhileNode, Prism::UntilNode, Prism::ForNode then arm(node, node.statements, "loop", false)
  end
  node.compact_child_nodes.each { |child| visit(child) }
end

visit(tree.value)
EDITS.sort_by { |edit| edit.first(3) }.each { |at, _, _, kind, text| puts [at, kind, JSON.generate(text)[1..-2]].join("\t") }
RB
}

mark_python() {
  python3 -I - "$1" <<'PY'
import ast
import json
import sys

with open(sys.argv[1], "rb") as handle:
    code = handle.read()
tree = ast.parse(code)
starts = [0]
for text in code.split(b"\n"):
    starts.append(starts[-1] + len(text) + 1)
DEFINE = """def s_(i, seen=set()):
    import os
    if os.environ.get("HITS") and i not in seen:
        seen.add(i)
        with open(os.environ["HITS"], "a") as to:
            to.write(i + "\\n")
"""
edits = [(0, 1, 0, "", DEFINE)]


def begin(node):
    first = min([node, *getattr(node, "decorator_list", [])], key=lambda one: one.lineno)
    back = 1 if first is not node else 0
    return starts[first.lineno - 1] + first.col_offset - back


def block(body, kind):
    at = begin(body[0])
    line = code[code.rfind(b"\n", 0, at) + 1:at].decode()
    edits.append((at, 1, float("-inf"), kind, 's_("%s"); ' if line.strip() else 's_("%s")\n' + line))


def arm(node, kind):
    at, to = begin(node), starts[node.end_lineno - 1] + node.end_col_offset
    edits.append((at, 1, at - to, kind, '(s_("%s") or ('))
    edits.append((to, 0, -at, "", "))"))


for node in ast.walk(tree):
    if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
        block(node.body, "function")
    elif isinstance(node, ast.Lambda):
        arm(node.body, "function")
    elif isinstance(node, ast.IfExp):
        arm(node.body, "branch")
        arm(node.orelse, "branch")
    elif isinstance(node, ast.If):
        block(node.body, "branch")
        if node.orelse and not code.startswith(b"elif", begin(node.orelse[0])):
            block(node.orelse, "branch")
    elif isinstance(node, (ast.For, ast.AsyncFor, ast.While)):
        block(node.body, "loop")
        if node.orelse:
            block(node.orelse, "branch")
    elif isinstance(node, ast.Try):
        for handler in node.handlers:
            block(handler.body, "branch")
        if node.orelse:
            block(node.orelse, "branch")
    elif isinstance(node, ast.match_case):
        block(node.body, "case")
    elif isinstance(node, (ast.ListComp, ast.SetComp, ast.GeneratorExp)):
        arm(node.elt, "loop")
    elif isinstance(node, ast.DictComp):
        arm(node.key, "loop")
for at, _, _, kind, text in sorted(edits, key=lambda edit: edit[:3]):
    print(at, kind, json.dumps(text)[1:-1], sep="\t")
PY
}

"mark_$1" "$2"
