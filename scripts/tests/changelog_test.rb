# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "open3"
require "stringio"
require "tmpdir"
require_relative "../changelog"

class ChangelogTest < Minitest::Test
  SCRIPT = File.expand_path("../changelog.rb", __dir__)
  ARGUMENT_WORDS = /(?:when |(?:argv|ARGV|arguments)\.(?:include\?|delete)\(|take_option\(arguments, )"([^"]+)"/

  def setup
    @root = Dir.mktmpdir("changelog-test")
    Dir.mkdir(File.join(@root, "changelog.d"))
    File.write(File.join(@root, "changelog.d", "README.md"), "# Not a fragment\n")
    @changelog = Changelog.new(@root)
    @out = StringIO.new
    @err = StringIO.new
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def fragment(name, frontmatter, body = "Rows did a thing. They now do it better.")
    path = File.join(@root, "changelog.d", name)
    File.write(path, "---\n#{frontmatter}\n---\n#{body}\n")
    path
  end

  def run_a_copy(*arguments)
    copy = File.join(@root, "scripts", "changelog.rb")
    FileUtils.mkdir_p(File.dirname(copy))
    FileUtils.cp(SCRIPT, copy)
    out, err, status = Open3.capture3("ruby", copy, *arguments, chdir: @root)
    [out, err, status.exitstatus]
  end

  def test_the_help_names_every_command_and_option
    words = File.read(SCRIPT).scan(ARGUMENT_WORDS).flatten
    refute_empty words
    words.each { |word| assert_match(/(?<![\w-])#{Regexp.escape(word)}(?![\w-])/, USAGE) }
  end

  def test_help_prints_the_usage_and_changes_nothing
    path = fragment("+h.md", "category: feature\nsection: Menu", "Helped.")
    [["--help"], ["-h"], ["check", "--help"], ["compile", "0.2.0", "--help"]].each do |arguments|
      assert_equal [USAGE, "", 0], run_a_copy(*arguments), arguments.join(" ")
    end
    assert File.exist?(path)
    refute File.exist?(File.join(@root, "CHANGELOG.md"))
  end

  def test_no_command_or_a_bad_one_prints_the_usage_and_exits_1
    [[], ["bogus"]].each { |arguments| assert_equal [USAGE, "", 1], run_a_copy(*arguments), arguments.join(" ") }
  end

  def test_an_option_and_its_value_are_taken_out_of_the_arguments
    arguments = ["0.2.0", "--summary", "A summary.", "--draft"]
    assert_equal "A summary.", take_option(arguments, "--summary")
    assert_equal ["0.2.0", "--draft"], arguments
    assert_nil take_option(arguments, "--summary")
    assert_equal ["0.2.0", "--draft"], arguments
  end

  def test_a_fragment_that_cannot_be_parsed_gives_no_fragment_and_says_why
    {
      "Just words.\n" => "no frontmatter block",
      "---\ncategory: [fix\n---\nBody.\n" => "frontmatter is not valid YAML",
      "---\n- fix\n---\nBody.\n" => "frontmatter must be a set of key: value lines"
    }.each do |text, reason|
      path = File.join(@root, "changelog.d", "+broken.md")
      File.write(path, text)
      parsed, errors, warnings = @changelog.parse_fragment(path)
      assert_nil parsed, reason
      assert_equal 1, errors.size, reason
      assert_match reason, errors.first
      assert_empty warnings
    end
  end

  def test_valid_fragment_passes
    path = fragment("+row-menu.md", "issues: [4]\npr: 2\ncategory: feature\nsection: Menu\nreleasenote: \"Click a row to switch accounts\"")
    assert_equal 0, @changelog.check([path], out: @out, err: @err)
    assert_match "1 fragment OK.", @out.string
    assert_empty @err.string
  end

  def test_check_with_no_paths_reads_every_pending_fragment_but_not_the_readme
    fragment("+a.md", "category: infra\nsection: Dev Infrastructure")
    fragment("+b.md", "category: fix\nsection: Menu")
    assert_equal 0, @changelog.check([], out: @out, err: @err)
    assert_match "2 fragments OK.", @out.string
  end

  def test_missing_frontmatter_fails
    path = File.join(@root, "changelog.d", "+bare.md")
    File.write(path, "Just words.\n")
    assert_equal 1, @changelog.check([path], out: @out, err: @err)
    assert_match "no frontmatter block", @err.string
  end

  def test_bad_fields_fail
    path = fragment("+bad.md", "issues: four\npr: four\ncategory: chore\nsection: \"\"\nowner: me", "")
    assert_equal 1, @changelog.check([path], out: @out, err: @err)
    errors = @err.string
    assert_match "unknown keys: owner", errors
    assert_match "category must be one of", errors
    assert_match "section is required", errors
    assert_match "body is empty", errors
    assert_match "issues must be a list", errors
    assert_match "pr must be a PR number", errors
  end

  def test_warnings_do_not_fail
    long = (["word"] * 25).join(" ")
    path = fragment("+warn.md", "category: infra\nsection: Brand New\nreleasenote: \"#{long}\"")
    assert_equal 0, @changelog.check([path], out: @out, err: @err)
    assert_match "releasenote has 25 words", @err.string
    assert_match "infra fragment has a releasenote", @err.string
    assert_match "section 'Brand New' is new", @err.string
  end

  def test_compile_orders_sections_puts_fixes_last_and_links
    fragment("+z.md", "category: fix\nsection: Menu\npr: 9", "Fixed the caret.")
    fragment("+y.md", "category: feature\nsection: Accounts", "Saved faster.")
    fragment("+x.md", "category: improvement\nsection: Menu\nissues: [1]", "Typed faster.")
    fragment("+w.md", "category: feature\nsection: Unlisted", "Something new.")
    date = Date.new(2026, 11, 14)
    assert_equal 0, @changelog.compile("0.2.0", summary: "A summary.", date: date, out: @out, err: @err)

    text = File.read(File.join(@root, "CHANGELOG.md"))
    assert_match "## 0.2.0 — November 14, 2026\n\nA summary.", text
    headings = text.scan(/^### (.+)$/).flatten
    assert_equal ["Menu", "Accounts", "Unlisted", "Bug Fixes"], headings
    assert_match "- Typed faster. ([#1](https://github.com/acarr/anelli/issues/1))", text
    assert_match "- Fixed the caret. ([#9](https://github.com/acarr/anelli/pull/9))", text
    assert_equal [], @changelog.pending_fragment_paths
    assert File.exist?(File.join(@root, "changelog.d", "README.md"))
  end

  def test_sections_not_listed_come_after_the_listed_ones_alphabetically
    fragment("+a.md", "category: feature\nsection: Zebra", "Striped.")
    fragment("+b.md", "category: feature\nsection: Apple", "Picked.")
    fragment("+c.md", "category: feature\nsection: Accounts", "Saved.")
    assert_equal 0, @changelog.compile("0.2.0", draft: true, out: @out, err: @err)
    assert_equal ["Accounts", "Apple", "Zebra"], @out.string.scan(/^### (.+)$/).flatten
  end

  def test_a_body_of_several_paragraphs_stays_inside_its_bullet
    fragment("+p.md", "category: feature\nsection: Menu\npr: 3", "First paragraph.\n\nSecond paragraph.")
    assert_equal 0, @changelog.compile("0.2.0", draft: true, out: @out, err: @err)
    assert_includes @out.string, "- First paragraph.\n\n  Second paragraph. ([#3](https://github.com/acarr/anelli/pull/3))"
  end

  def test_when_git_rm_fails_compile_writes_nothing_so_it_can_be_run_again
    path = fragment("+g.md", "category: feature\nsection: Menu", "Kept.")
    @changelog.define_singleton_method(:remove_tracked_fragments) { |_| false }
    assert_equal 1, @changelog.compile("0.2.0", out: @out, err: @err)
    assert_match "nothing was changed", @err.string
    assert File.exist?(path)
    refute File.exist?(File.join(@root, "CHANGELOG.md"))
  end

  def test_compile_puts_the_new_release_above_older_ones
    File.write(File.join(@root, "CHANGELOG.md"), "# Changelog\n\nIntro.\n\n## 0.1.0 — January 1, 2026\n\n- Old.\n")
    fragment("+new.md", "category: feature\nsection: Menu", "New.")
    assert_equal 0, @changelog.compile("0.2.0", date: Date.new(2026, 11, 14), out: @out, err: @err)
    text = File.read(File.join(@root, "CHANGELOG.md"))
    assert text.index("## 0.2.0") < text.index("## 0.1.0")
    assert text.index("Intro.") < text.index("## 0.2.0")
  end

  def test_draft_changes_nothing
    path = fragment("+d.md", "category: feature\nsection: Menu", "Drafted.")
    assert_equal 0, @changelog.compile("0.2.0", draft: true, out: @out, err: @err)
    assert_match "- Drafted.", @out.string
    assert File.exist?(path)
    refute File.exist?(File.join(@root, "CHANGELOG.md"))
  end

  def test_compile_rejects_a_bad_version_and_an_empty_pool
    assert_equal 1, @changelog.compile("v2", out: @out, err: @err)
    assert_match "not a SemVer version", @err.string
    assert_equal 1, @changelog.compile("0.2.0", out: @out, err: @err)
    assert_match "no pending fragments", @err.string
  end
end
