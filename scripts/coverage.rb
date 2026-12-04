#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"

ROOT = File.expand_path("..", __dir__)
USAGE = <<~TEXT
  Turns an xccov JSON report into Markdown tables of line coverage: one row per
  target, and with --files one row per source file. Test bundles are left out.

  Usage:
    xcrun xccov view --report --json <result.xcresult> | ruby scripts/coverage.rb [--files]
    ruby scripts/coverage.rb [--files] coverage.json
    ruby scripts/coverage.rb --help (or -h)

  CI runs the app's tests with -enableCodeCoverage YES and adds the per-file
  table to the job summary.
TEXT

def coverage_markdown(report, files: false)
  targets = report.fetch("targets").reject { |target| target["name"].end_with?(".xctest") }
  markdown = coverage_table("Target", targets.map { |target| coverage_row(target["name"], target) })
  return markdown unless files

  file_rows = targets.flat_map { |target| target["files"] }
                     .sort_by { |file| file["path"] }
                     .map { |file| coverage_row(repo_relative(file["path"]), file) }
  markdown + "\n<details><summary>#{file_rows.size} files</summary>\n\n" \
             "#{coverage_table('File', file_rows)}\n</details>\n"
end

def coverage_row(name, entry)
  percent = format("%.1f%%", entry["lineCoverage"] * 100)
  "| #{name} | #{percent} | #{entry['coveredLines']} of #{entry['executableLines']} |"
end

def coverage_table(heading, rows)
  "| #{heading} | Line coverage | Lines |\n|---|---:|---:|\n#{rows.join("\n")}\n"
end

def repo_relative(path)
  path.delete_prefix("#{ROOT}/")
end

if __FILE__ == $PROGRAM_NAME
  if ARGV.include?("--help") || ARGV.include?("-h")
    puts USAGE
    exit 0
  end
  files = !ARGV.delete("--files").nil?
  puts coverage_markdown(JSON.parse(ARGF.read), files: files)
end
