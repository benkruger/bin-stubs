#!/usr/bin/env bash

ancestor_names() {
  echo .rubocop.yml
}

rubocop_seeds() {
  local path configs=() leaving='\.\./|<%|://|["'"'"'[:space:][][~/]'
  while IFS= read -r path; do
    [ ! -f "$path" ] || configs+=("$path")
  done < <(
    git ls-files --cached --others --exclude-standard -- ':(glob)**/*.yml' "${LEFT_OUT[@]+"${LEFT_OUT[@]/#/:(exclude,literal)}"}"
    configs_above .rubocop.yml
  )
  [ "${ROOT_APP:-0}" != 1 ] || leaving=.
  [ "${#configs[@]}" -gt 0 ] || return 0
  path="$(grep -lE '^(inherit_from|require|plugins):' -- "${configs[@]}" | tr '\n' '\0' | xargs -0 grep -E "$leaving" /dev/null)" || true
  [ -n "$path" ] || return 0
  BUNDLE_GEMFILE="$PWD/Gemfile" bundle exec ruby - "${configs[@]}" <<'RB' 2>/dev/null || printf 'unresolved\t.rubocop.yml\n'
require "rubocop"

module Reads
  def load_yaml_configuration(path)
    pinned = Gem.path.any? { |folder| path.start_with?("#{File.realpath(folder)}/", "#{folder}/") if File.directory?(folder) }
    puts "input\t#{path}" unless pinned
    super
  end
end

RuboCop::ConfigLoader.singleton_class.prepend(Reads)
ARGV.each do |path|
  next unless File.basename(path) == ".rubocop.yml"

  RuboCop::ConfigLoader.load_file(File.expand_path(path), check: false)
end
RB
}

outside_seeds() {
  rubocop_seeds
  [ -f Gemfile.lock ] || return 0
  BUNDLE_GEMFILE="$PWD/Gemfile" ruby -rbundler - <<'RB' 2>/dev/null || printf 'unresolved\tGemfile.lock\n'
lock = Bundler::LockfileParser.new(Bundler.read_file("Gemfile.lock"))
lock.sources.each do |source|
  local = [Bundler::Source::Path, Bundler::Source::Gemspec].include?(source.class)
  puts "path\t#{File.expand_path(source.path.to_s, Dir.pwd)}" if local
end
RB
}
