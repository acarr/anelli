# frozen_string_literal: true

require "minitest/autorun"
require "ripper"
require "yaml"

class CommentRulesTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  MAIN = YAML.load_file(File.join(ROOT, ".swiftlint.yml"))
  COMMENTS_ONLY = YAML.load_file(File.join(ROOT, ".swiftlint-comments.yml"))
  RUBY_DIRECTIVES = ["# frozen_string_literal: true"].freeze
  RUBY_COMMENT_TOKENS = %i[on_comment on_embdoc_beg on_embdoc on_embdoc_end].freeze

  def tracked(pattern)
    Dir.chdir(ROOT) { `git ls-files -z -- '#{pattern}'`.split("\0").select { |path| File.file?(path) } }
  end

  def under?(path, folders)
    folders.any? { |folder| path == folder || path.start_with?("#{folder}/") }
  end

  def linted?(config, path)
    under?(path, config.fetch("included")) && !under?(path, config.fetch("excluded", []))
  end

  def ruby_comments(source)
    Ripper.lex(source).select { |(line, _), type, text| RUBY_COMMENT_TOKENS.include?(type) && !(line == 1 && text.start_with?("#!")) }
          .map { |_, _, text| text.strip } - RUBY_DIRECTIVES
  end

  def test_the_no_comments_rule_is_the_same_in_both_swiftlint_files
    assert_equal MAIN.dig("custom_rules", "no_comments"), COMMENTS_ONLY.dig("custom_rules", "no_comments")
  end

  def test_the_comments_only_file_runs_no_other_rule
    assert_equal ["custom_rules"], COMMENTS_ONLY.fetch("only_rules")
    assert_equal ["no_comments"], COMMENTS_ONLY.fetch("custom_rules").keys
  end

  def test_every_swift_file_is_under_one_of_the_two_swiftlint_files
    swift = tracked("*.swift")
    refute_empty swift
    outside = swift.reject { |path| linted?(MAIN, path) || linted?(COMMENTS_ONLY, path) }
    assert_empty outside, "No SwiftLint file lints these, so a comment there would pass"
  end

  def test_no_ruby_file_has_a_comment
    ruby = tracked("*.rb")
    refute_empty ruby
    found = ruby.flat_map { |path| ruby_comments(File.read(File.join(ROOT, path))).map { |text| "#{path}: #{text}" } }
    assert_empty found, "Say it in a name, a test or the script's --help"
  end

  def test_a_ruby_comment_is_found_and_a_shebang_a_directive_and_a_hash_in_a_string_are_not
    source = "#!/usr/bin/env ruby\n# frozen_string_literal: true\n\nputs \"# words\" # why\nputs <<~TEXT\n  ## Heading\nTEXT\n"
    assert_equal ["# why"], ruby_comments(source)
  end

  def test_a_ruby_block_comment_is_found
    assert_equal ["=begin", "why", "=end"], ruby_comments("puts 1\n=begin\nwhy\n=end\nputs 2\n")
  end
end
