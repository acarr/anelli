# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

class LegibilityRulesTest < Minitest::Test
  CONFIG = YAML.load_file(File.expand_path("../../.swiftlint.yml", __dir__))
  RULES = CONFIG.fetch("custom_rules")

  def pattern(name)
    Regexp.new(RULES.fetch(name).fetch("regex"))
  end

  def assert_flags(name, lines)
    missed = lines.grep_v(pattern(name))
    assert_empty missed, "#{name} should flag these"
  end

  def refute_flags(name, lines)
    flagged = lines.grep(pattern(name))
    assert_empty flagged, "#{name} should not flag these"
  end

  def test_a_bool_parameter_with_no_label_is_flagged
    assert_flags "no_unlabeled_bool_parameter", [
      "func setDone(_ done: Bool, row: SmartRow) {",
      "    private func setPillMode(_ isPill: Bool, card: CGRect) {",
      "init(_ isOn: Bool) {",
      "convenience init?(_ name: String, _ hidden: Bool) {",
      "func store<Value>(_ value: Value, _ replace: Bool) {",
      "func flip(_ flag: inout Bool) {",
      "func choose(_ pick: (Int) -> Int, _ fast: Bool) {"
    ]
  end

  def test_a_labeled_bool_an_override_and_a_bool_in_a_closure_type_are_not_flagged
    refute_flags "no_unlabeled_bool_parameter", [
      "func mark(_ row: SmartRow, done: Bool) {",
      "func setPillMode(on isPill: Bool, card: CGRect) {",
      "override func setSelected(_ selected: Bool, animated: Bool) {",
      "func onChange(_ action: (Bool) -> Void) {",
      "func store(_ flags: [Bool]) {",
      "var onToggle: (_ isOn: Bool) -> Void",
      "editor.setDone(true, row: row)"
    ]
  end

  def test_an_abbreviated_name_is_flagged
    assert_flags "no_abbreviations", [
      "let mgr = PadManager()",
      "var tmp: [Row] = []",
      "func cb() {",
      "func load(cfg: Config) {",
      "} catch let err {",
      "case .failure(let err):",
      "rows.map { idx in idx + 1 }",
      "pairs.forEach { key, val in print(key, val) }"
    ]
  end

  def test_a_whole_word_a_longer_name_and_a_member_are_not_flagged
    refute_flags "no_abbreviations", [
      "let manager = PadManager()",
      "let string = row.text",
      "let value = 1",
      "let response = try await request.res",
      "func message(for error: Error) -> String {",
      "rows.map { index in index + 1 }"
    ]
  end

  def test_an_unowned_stored_reference_is_flagged
    assert_flags "unowned_reference", [
      "unowned let host: EditorHost",
      "    private unowned var host: EditorHost",
      "unowned private var host: EditorHost",
      "unowned(safe) let host: EditorHost",
      "unowned(unsafe) var host: EditorHost",
      "unowned(unsafe) private(set) var host: EditorHost"
    ]
  end

  def test_an_unowned_capture_and_a_weak_reference_are_not_flagged
    refute_flags "unowned_reference", [
      "rows.forEach { [unowned self] row in show(row) }",
      "onChange = { [unowned self, weak pad] in",
      "onChange = { [unowned host = self.host] in let row = host.row }",
      "weak var host: EditorHost?",
      "let unownedRows = 1"
    ]
  end

  def test_an_unowned_stored_reference_is_an_error
    assert_includes CONFIG.fetch("only_rules"), "custom_rules"
    assert_equal "error", RULES.dig("unowned_reference", "severity")
  end

  def test_no_rule_here_reads_comments_or_strings
    %w[no_unlabeled_bool_parameter no_abbreviations unowned_reference].each do |name|
      assert_equal %w[comment doccomment string], RULES.fetch(name).fetch("excluded_match_kinds").sort, name
    end
  end

end
