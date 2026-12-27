#!/usr/bin/env bash

ruby_scan() {
  local dir="$1" path full=()
  shift
  for path in "$@"; do
    full+=("$ROOT/$path")
  done
  (cd "./$dir" && GUARDS_ROOT="$ROOT" ruby - "${full[@]}") <<'RB'
require "ripper"

SKIPS = %w[skip skip_until].freeze
MARKS = %w[pending xit xdescribe xcontext xspecify xexample fit fdescribe fcontext fspecify fexample focus].freeze
GROUPS = %w[it specify example scenario describe context feature].freeze
CASES = %w[it specify example scenario].freeze
OPTIONS = %w[skip focus pending].freeze
SUFFIXED = /_(?:test|spec)\.rb\z/.freeze
HELPER = %r{(?:\A|/)(?:test|spec)/(?:.*/)?(?:[^/]*_helper\.rb|support/.*\.rb)\z}.freeze
MAGIC = {
  "frozen_string_literal" => /\A(?:true|false)\z/i,
  "encoding" => /\A[\w.-]+\z/,
  "coding" => /\A[\w.-]+\z/,
  "warn_indent" => /\A(?:true|false)\z/i,
  "shareable_constant_value" => /\A(?:none|literal|experimental_everything|experimental_copy)\z/
}.freeze
ROOT = ENV.fetch("GUARDS_ROOT")

def pin_note(path)
  dir = File.dirname(path)
  pin = nil
  loop do
    pin = dir == "." ? ".ruby-version" : File.join(dir, ".ruby-version")
    break if File.file?(File.join(ROOT, pin))
    return "no .ruby-version in this repo" if dir == "."

    dir = File.dirname(dir)
  end
  text = File.read(File.join(ROOT, pin)).strip.delete_prefix("ruby-")
  return "picked by #{pin}" if RUBY_VERSION == text || RUBY_VERSION.start_with?("#{text}.")

  "though #{pin} pins #{text}"
end

class Reader < Ripper::SexpBuilderPP
  attr_reader :failure, :comments, :magic

  def initialize(*)
    super
    @comments = []
    @magic = []
  end

  %i[comment embdoc_beg embdoc embdoc_end].each do |event|
    define_method(:"on_#{event}") do |token|
      @comments << [lineno, token]
      super(token)
    end
  end

  def on_magic_comment(name, value)
    @magic << [name.downcase.tr("-", "_"), value]
    super
  end

  def on_parse_error(message)
    @failure ||= [lineno, message]
    super
  end

  alias compile_error on_parse_error
end

def keyword?(node, *words)
  node.is_a?(Array) && node[0] == :var_ref && node[1].is_a?(Array) && node[1][0] == :@kw && words.include?(node[1][1])
end

def symbol_name(node)
  return nil unless node.is_a?(Array) && node[0] == :symbol_literal && node[1].is_a?(Array)

  node[1][1][1]
end

def key_name(node)
  node[0] == :@label ? node[1].delete_suffix(":") : symbol_name(node)
end

Call = Struct.new(:name, :line, :receiver, :args)

def call_of(node)
  receiver = args = nil
  name =
    case node[0]
    when :vcall, :fcall then node[1]
    when :command
      args = node[2]
      node[1]
    when :call
      receiver = node[1]
      node[3]
    when :command_call
      receiver = node[1]
      args = node[4]
      node[3]
    when :method_add_arg
      inner = call_of(node[1])
      return nil unless inner

      return Call.new(inner.name, inner.line, inner.receiver, node[2])
    end
  return nil unless name.is_a?(Array) && name[0].is_a?(Symbol) && name[2].is_a?(Array)

  Call.new(name[1], name[2][0], receiver, args)
end

def arguments(args)
  args = args[1] if args.is_a?(Array) && args[0] == :arg_paren
  return [[], false] unless args.is_a?(Array)
  return [args[1], args[2] ? true : false] if args[0] == :args_add_block

  [args, false]
end

def marked?(list)
  list.any? do |arg|
    next true if OPTIONS.include?(symbol_name(arg))
    next false unless arg.is_a?(Array) && arg[0] == :bare_assoc_hash

    arg[1].any? do |pair|
      pair[0] == :assoc_new && OPTIONS.include?(key_name(pair[1])) && !keyword?(pair[2], "false", "nil")
    end
  end
end

def bodiless?(call, list)
  return false unless CASES.include?(call.name) && list[0].is_a?(Array) && list[0][0] == :string_literal

  call.name != "example" || list.length == 1
end

class Walk
  attr_reader :hits, :skips

  def initialize(kind)
    @kind = kind
    @hits = []
    @skips = []
  end

  def visit(node, block = false)
    return unless node.is_a?(Array)

    if node[0] == :method_add_block
      visit(node[1], true)
      visit(node[2])
      return
    end
    call = call_of(node)
    if call
      @hits << call.line if call.name == "silence_warnings" && call.receiver.nil? && block
      skip(call, block) if @kind
      visit(call.receiver)
      visit(call.args)
      return
    end
    node.each { |child| visit(child) }
  end

  private

  def skip(call, block)
    return unless call.receiver.nil? || (call.receiver[0] == :var_ref && call.receiver[1][1] == "RSpec")

    if SKIPS.include?(call.name)
      @skips << call.line
    elsif @kind == :suffixed
      list, passed = arguments(call.args)
      @skips << call.line if MARKS.include?(call.name) ||
                             (GROUPS.include?(call.name) && marked?(list)) ||
                             (!block && !passed && bodiless?(call, list))
    end
  end
end

def magic_line?(text, names)
  text = text.strip
  emacs = text.match?(/\A#\s*-\*-.*-\*-\z/)
  pairs = text.downcase.tr("-", "_").scan(/([a-z_]+)\s*[:=]\s*"?([\w.]+)/).select { |name, _| MAGIC.key?(name) }
  return false if pairs.empty? || !(emacs || text.match?(/\A#\s*[\w-]+\s*[:=]\s*[\w.-]+\z/))

  pairs.all? { |name, _| names.any? { |seen, value| seen == name && value.match?(MAGIC[name]) } } &&
    names.none? { |seen, value| pairs.any? { |name, _| name == seen } && !value.match?(MAGIC[seen]) }
end

def comment_numbers(source, reader)
  first_code = source.each_line.with_index(1).find { |line, _| !line.match?(/\A\s*(?:#|$)/) }
  limit = first_code ? first_code[1] : source.lines.length + 1
  reader.comments.reject do |line, token|
    (line == 1 && token.start_with?("#!")) || (line < limit && magic_line?(token, reader.magic))
  end.map(&:first)
end

ARGV.each do |full|
  path = full.delete_prefix("#{ROOT}/")
  source = File.read(full, encoding: "UTF-8")
  reader = Reader.new(source, path)
  tree = reader.parse
  if reader.failure || reader.error? || tree.nil?
    line, message = reader.failure || [1, "syntax error"]
    puts "error #{path}:#{line}: Ruby #{RUBY_VERSION} (#{pin_note(path)}) cannot parse it (#{message})"
    next
  end
  comment_numbers(source, reader).uniq.each { |number| puts "comment #{path}:#{number}" }
  kind = if path.match?(SUFFIXED) then :suffixed
         elsif path.match?(HELPER) then :helper
         end
  walk = Walk.new(kind)
  walk.visit(tree)
  walk.hits.compact.uniq.sort.each { |line| puts "hit #{path}:#{line}" }
  walk.skips.compact.uniq.sort.each { |line| puts "skip #{path}:#{line}" }
end
RB
}
