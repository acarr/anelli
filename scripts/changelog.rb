#!/usr/bin/env ruby
# frozen_string_literal: true

require "date"
require "yaml"

ROOT = File.expand_path("..", __dir__)
USAGE = <<~TEXT
  Validates changelog fragments and compiles them into a release.

  Usage:
    ruby scripts/changelog.rb check [fragment.md ...]
    ruby scripts/changelog.rb compile <version> [--summary "..."] [--draft]
    ruby scripts/changelog.rb --help (or -h)

  `check` validates the given fragments, or every pending one. Exits 1 on an error.

  `compile` turns the pending fragments into a new section at the top of
  CHANGELOG.md, then deletes them (`git rm` for tracked ones). `--draft` prints
  the section and changes nothing.

  The fragment format is documented in changelog.d/README.md.
TEXT

ISSUE_URL = "https://github.com/acarr/anelli/issues/"
PULL_REQUEST_URL = "https://github.com/acarr/anelli/pull/"

VERSION_PATTERN = /\A\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?\z/
CATEGORIES = %w[feature improvement fix infra].freeze
KEYS = %w[issues pr category section releasenote].freeze
RELEASENOTE_WORD_LIMIT = 20

SECTIONS = [
  "Menu",
  "Menu Bar Icon",
  "Settings",
  "Accounts",
  "Auto-Switch",
  "Setup",
  "Updates",
  "Packaging",
  "Dev Infrastructure",
].freeze
BUG_FIXES = "Bug Fixes"

Fragment = Struct.new(:path, :issues, :pr, :category, :section, :releasenote, :body, keyword_init: true) do
  def name
    File.basename(path)
  end

  def heading
    category == "fix" ? BUG_FIXES : section
  end

  def user_facing?
    !releasenote.to_s.strip.empty?
  end

  def links
    issue_links = Array(issues).map { |number| "[##{number}](#{ISSUE_URL}#{number})" }
    pull = pr ? ["[##{pr}](#{PULL_REQUEST_URL}#{pr})"] : []
    issue_links + pull
  end
end

class Changelog
  attr_reader :root

  def initialize(root = ROOT)
    @root = root
  end

  def fragments_dir
    File.join(root, "changelog.d")
  end

  def changelog_path
    File.join(root, "CHANGELOG.md")
  end

  def pending_fragment_paths
    Dir.glob(File.join(fragments_dir, "*.md")).reject { |path| File.basename(path) == "README.md" }.sort
  end

  def parse_fragment(path)
    source = File.read(path)
    match = source.match(/\A---\s*\n(.*?)\n---\s*\n(.*)\z/m)
    return [nil, ["no frontmatter block (--- ... ---)"], []] unless match

    fields = begin
      YAML.safe_load(match[1]) || {}
    rescue Psych::SyntaxError => e
      return [nil, ["frontmatter is not valid YAML: #{e.message}"], []]
    end
    return [nil, ["frontmatter must be a set of key: value lines"], []] unless fields.is_a?(Hash)

    fragment = Fragment.new(
      path: path,
      issues: fields["issues"],
      pr: fields["pr"],
      category: fields["category"],
      section: fields["section"],
      releasenote: fields["releasenote"],
      body: match[2].strip
    )
    errors, warnings = validate(fragment, fields.keys)
    [fragment, errors, warnings]
  end

  def validate(fragment, keys)
    errors = []
    warnings = []

    unknown = keys - KEYS
    errors << "unknown keys: #{unknown.join(', ')} (allowed: #{KEYS.join(', ')})" if unknown.any?
    errors << "category must be one of: #{CATEGORIES.join(', ')}" unless CATEGORIES.include?(fragment.category)
    errors << "section is required" if fragment.section.to_s.strip.empty?
    errors << "body is empty — it becomes the CHANGELOG.md entry" if fragment.body.empty?

    issues = fragment.issues
    unless issues.nil? || (issues.is_a?(Array) && issues.all? { |number| number.is_a?(Integer) && number.positive? })
      errors << "issues must be a list of GitHub issue numbers, like [12]"
    end
    errors << "pr must be a PR number, like 4" unless fragment.pr.nil? || (fragment.pr.is_a?(Integer) && fragment.pr.positive?)
    errors << "releasenote must be a single line of text" unless fragment.releasenote.nil? || fragment.releasenote.is_a?(String)

    if fragment.user_facing?
      word_count = fragment.releasenote.split.size
      warnings << "releasenote has #{word_count} words (aim for #{RELEASENOTE_WORD_LIMIT} or fewer)" if word_count > RELEASENOTE_WORD_LIMIT
      warnings << "infra fragment has a releasenote — users will see it" if fragment.category == "infra"
    end
    if fragment.section && !SECTIONS.include?(fragment.section)
      warnings << "section '#{fragment.section}' is new (known: #{SECTIONS.join(', ')})"
    end

    [errors, warnings]
  end

  def load_fragments(paths, out: $stderr)
    failed = false
    fragments = paths.map do |path|
      fragment, errors, warnings = parse_fragment(path)
      relative = path.delete_prefix("#{root}/")
      warnings.each { |warning| out.puts "warning: #{relative}: #{warning}" }
      errors.each { |error| out.puts "error: #{relative}: #{error}" }
      failed ||= errors.any?
      fragment
    end
    [fragments, !failed]
  end

  def ordered_groups(fragments)
    groups = fragments.group_by(&:heading)
    known = SECTIONS.select { |section| groups.key?(section) }
    unknown = (groups.keys - SECTIONS - [BUG_FIXES]).sort
    headings = known + unknown + (groups.key?(BUG_FIXES) ? [BUG_FIXES] : [])
    headings.map { |heading| [heading, groups[heading].sort_by { |f| [CATEGORIES.index(f.category), f.pr || 0, f.name] }] }
  end

  def changelog_section(fragments, version:, date:, summary:)
    lines = ["## #{version} — #{date.strftime('%B %-d, %Y')}", ""]
    lines << summary << "" if summary
    ordered_groups(fragments).each do |heading, group|
      lines << "### #{heading}" << ""
      group.each do |fragment|
        body = fragment.body.gsub(/\n(?=.)/, "\n  ")
        body += " (#{fragment.links.join(', ')})" if fragment.links.any?
        lines << "- #{body}" << ""
      end
    end
    lines.join("\n")
  end

  def prepend_to_changelog(section)
    existing = File.exist?(changelog_path) ? File.read(changelog_path) : "# Changelog\n\n"
    first_release = existing.index(/^## /)
    updated = first_release ? existing.insert(first_release, section + "\n") : existing.rstrip + "\n\n" + section
    File.write(changelog_path, updated)
  end

  def tracked_by_git?(path)
    system("git", "-C", root, "ls-files", "--error-unmatch", path, out: File::NULL, err: File::NULL)
  end

  def remove_tracked_fragments(fragments)
    tracked = fragments.map(&:path).select { |path| tracked_by_git?(path) }
    return true if tracked.empty?

    system("git", "-C", root, "rm", "-q", "-f", "--", *tracked)
  end

  def check(paths, out: $stdout, err: $stderr)
    paths = pending_fragment_paths if paths.empty?
    if paths.empty?
      out.puts "No pending fragments in changelog.d/."
      return 0
    end

    _, ok = load_fragments(paths, out: err)
    return 1 unless ok

    out.puts "#{paths.size} fragment#{paths.size == 1 ? '' : 's'} OK."
    0
  end

  def compile(version, summary: nil, draft: false, date: Date.today, out: $stdout, err: $stderr)
    unless version.to_s.match?(VERSION_PATTERN)
      err.puts "Error: '#{version}' is not a SemVer version like 1.2.0 or 1.2.0-beta.1"
      return 1
    end
    paths = pending_fragment_paths
    if paths.empty?
      err.puts "Error: no pending fragments in changelog.d/ — nothing to release."
      return 1
    end
    fragments, ok = load_fragments(paths, out: err)
    return 1 unless ok

    section = changelog_section(fragments, version: version, date: date, summary: summary)
    if draft
      out.puts "=== CHANGELOG.md (new section) ===", "", section
      out.puts "=== Fragments to delete (#{fragments.size}) ===", fragments.map(&:name)
      return 0
    end

    unless remove_tracked_fragments(fragments)
      err.puts "Error: git rm of the fragments failed — nothing was changed. Fix the git error and re-run."
      return 1
    end
    prepend_to_changelog(section)
    fragments.each { |fragment| File.delete(fragment.path) if File.exist?(fragment.path) }

    out.puts "Compiled #{version}: CHANGELOG.md +#{fragments.size} entries; fragments deleted."
    0
  end
end

def take_option(arguments, name)
  index = arguments.index(name)
  return nil unless index

  value = arguments.slice!(index, 2)[1]
  abort "Error: #{name} needs a value." if value.to_s.strip.empty?
  value
end

if __FILE__ == $PROGRAM_NAME
  if ARGV.include?("--help") || ARGV.include?("-h")
    puts USAGE
    exit 0
  end
  command, *arguments = ARGV
  changelog = Changelog.new
  case command
  when "check"
    exit changelog.check(arguments)
  when "compile"
    draft = !arguments.delete("--draft").nil?
    summary = take_option(arguments, "--summary")
    abort "Usage: ruby scripts/changelog.rb compile <version> [--summary \"...\"] [--draft]" if arguments.empty?
    exit changelog.compile(arguments.first, summary: summary, draft: draft)
  else
    puts USAGE
    exit 1
  end
end
