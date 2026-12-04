# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "../coverage"

class CoverageTest < Minitest::Test
  SCRIPT = File.expand_path("../coverage.rb", __dir__)
  ARGUMENT_WORDS = /(?:when |(?:argv|ARGV|arguments)\.(?:include\?|delete)\(|take_option\(arguments, )"([^"]+)"/

  def entry(covered, lines, **fields)
    { "lineCoverage" => covered.fdiv(lines), "coveredLines" => covered, "executableLines" => lines, **fields }
  end

  def report
    app_files = [entry(1, 4, "path" => File.join(ROOT, "Anelli/App/B.swift")), entry(3, 4, "path" => File.join(ROOT, "Anelli/App/A.swift"))]
    test_files = [entry(9, 9, "path" => File.join(ROOT, "AnelliTests/ATests.swift"))]
    { "targets" => [entry(4, 8, "name" => "Anelli.app", "files" => app_files),
                    entry(9, 9, "name" => "AnelliTests.xctest", "files" => test_files)] }
  end

  def run_script(*arguments, input: "")
    out, err, status = Open3.capture3("ruby", SCRIPT, *arguments, stdin_data: input)
    [out, err, status.exitstatus]
  end

  def test_a_target_row_gives_its_line_coverage_and_lines
    assert_equal "| Target | Line coverage | Lines |\n|---|---:|---:|\n| Anelli.app | 50.0% | 4 of 8 |\n", coverage_markdown(report)
  end

  def test_test_bundles_are_left_out_of_the_tables
    markdown = coverage_markdown(report, files: true)
    refute_includes markdown, "AnelliTests"
    refute_includes markdown, ".xctest"
  end

  def test_files_adds_a_row_per_source_file_by_its_path_in_the_repo
    markdown = coverage_markdown(report, files: true)
    assert_equal ["Anelli/App/A.swift", "Anelli/App/B.swift"], markdown.scan(%r{^\| (Anelli/\S+) \|}).flatten
    assert_includes markdown, "<details><summary>2 files</summary>"
    assert_includes markdown, "| Anelli/App/A.swift | 75.0% | 3 of 4 |"
  end

  def test_the_report_comes_from_standard_input_or_a_file
    assert_equal [coverage_markdown(report, files: true), "", 0], run_script("--files", input: JSON.generate(report))
    Dir.mktmpdir do |folder|
      path = File.join(folder, "coverage.json")
      File.write(path, JSON.generate(report))
      assert_equal [coverage_markdown(report), "", 0], run_script(path)
    end
  end

  def test_help_prints_the_usage_and_reads_no_report
    [["--help"], ["-h"], ["--files", "--help"]].each do |arguments|
      assert_equal [USAGE, "", 0], run_script(*arguments), arguments.join(" ")
    end
  end

  def test_the_help_names_every_option
    words = File.read(SCRIPT).scan(ARGUMENT_WORDS).flatten
    refute_empty words
    words.each { |word| assert_match(/(?<![\w-])#{Regexp.escape(word)}(?![\w-])/, USAGE) }
  end
end
