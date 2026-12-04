# frozen_string_literal: true

require "minitest/autorun"
require_relative "../repo-audit"

class RepoAuditTest < Minitest::Test
  ADMIN = { "actor_type" => "RepositoryRole", "actor_id" => 5, "bypass_mode" => "always" }.freeze

  def main_ruleset(rules: RepoAudit::MAIN_RULES, checks: RepoAudit::REQUIRED_CHECKS, bypass: [ADMIN])
    {
      "target" => "branch", "enforcement" => "active", "bypass_actors" => bypass,
      "conditions" => { "ref_name" => { "include" => ["~DEFAULT_BRANCH"], "exclude" => [] } },
      "rules" => rules.map do |type|
        next { "type" => type } unless type == "required_status_checks"

        { "type" => type, "parameters" => { "required_status_checks" => checks.map { |context| { "context" => context } } } }
      end,
    }
  end

  def tag_ruleset(rules: RepoAudit::TAG_RULES, enforcement: "active")
    { "target" => "tag", "enforcement" => enforcement, "bypass_actors" => [ADMIN],
      "conditions" => { "ref_name" => { "include" => ["refs/tags/v*"] } }, "rules" => rules.map { |type| { "type" => type } } }
  end

  def test_a_complete_main_ruleset_passes
    assert_empty RepoAudit.main_ruleset_problems([main_ruleset])
  end

  def test_main_needs_every_rule_and_check
    found = RepoAudit.main_ruleset_problems([main_ruleset(rules: RepoAudit::MAIN_RULES - ["non_fast_forward"], checks: ["Lint"])])
    assert_includes found, "main's ruleset lacks the non_fast_forward rule"
    assert_includes found, "main's ruleset does not require Build + unit tests, Changelog required"
  end

  def test_only_the_admin_role_may_bypass
    found = RepoAudit.main_ruleset_problems([main_ruleset(bypass: [ADMIN, { "actor_type" => "Integration", "actor_id" => 99 }])])
    assert_equal ["main's ruleset: Integration 99 can bypass it (only the admin role may)"], found
  end

  def test_a_ruleset_in_evaluate_mode_protects_nothing
    assert_equal ["no active ruleset protects v* tags"], RepoAudit.tag_ruleset_problems([tag_ruleset(enforcement: "evaluate")])
    assert_equal ["no active ruleset protects main"], RepoAudit.main_ruleset_problems([tag_ruleset])
  end

  def test_release_tags_need_create_update_and_delete_rules
    assert_empty RepoAudit.tag_ruleset_problems([tag_ruleset])
    assert_equal ["the v* tag ruleset lacks the creation rule"], RepoAudit.tag_ruleset_problems([tag_ruleset(rules: %w[update deletion])])
  end

  def test_the_release_environment_needs_the_owner_and_tags_only
    environment = {
      "protection_rules" => [{ "type" => "required_reviewers", "reviewers" => [{ "type" => "User", "reviewer" => { "login" => "acarr" } }] }],
      "deployment_branch_policy" => { "protected_branches" => false, "custom_branch_policies" => true },
    }
    assert_empty RepoAudit.environment_problems(environment, [{ "type" => "tag", "name" => "v*" }])
    assert_equal ["there is no release environment"], RepoAudit.environment_problems(nil, nil)
    found = RepoAudit.environment_problems(environment.merge("protection_rules" => []), [{ "type" => "branch", "name" => "main" }])
    assert_equal 2, found.size
  end

  def test_repo_level_secrets_are_refused
    assert_empty RepoAudit.secret_problems([])
    assert_equal 1, RepoAudit.secret_problems([{ "name" => "NOTARY_KEY_P8" }]).size
  end

  def test_finds_the_third_party_actions_in_workflows
    text = <<~YAML
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7
      - uses: dorny/paths-filter@ceb8a2b8f2d89434be7ff52d3de7ec3738c5cc9d
      - uses: github/codeql-action/upload-sarif@0123456789abcdef0123456789abcdef01234567
      - uses: zizmorcore/zizmor-action@45d7276c9ca790aabd705e31ca99c6185c3e76dd
    YAML
    assert_equal %w[dorny/paths-filter zizmorcore/zizmor-action], RepoAudit.third_party_actions([text, text])
  end

  def test_the_real_workflows_use_only_pinned_actions
    texts = Dir.glob(File.join(RepoAudit::ROOT, ".github", "workflows", "*.yml")).map { |path| File.read(path) }
    refute_empty texts
    unpinned = texts.flat_map { |text| text.scan(/uses:\s*(\S+)/).flatten }.grep_v(/@\h{40}\z/)
    assert_empty unpinned
  end

  def test_actions_settings
    good = [{ "allowed_actions" => "selected", "sha_pinning_required" => true },
            { "github_owned_allowed" => true, "verified_allowed" => false, "patterns_allowed" => ["dorny/paths-filter@*"] },
            { "default_workflow_permissions" => "read", "can_approve_pull_request_reviews" => false },
            { "approval_policy" => "all_external_contributors" }]
    assert_empty RepoAudit.actions_problems(*good, ["dorny/paths-filter"])
    found = RepoAudit.actions_problems({ "allowed_actions" => "all" }, {}, { "default_workflow_permissions" => "write" },
                                       { "approval_policy" => "first_time_contributors" }, [])
    assert_equal 4, found.size
    assert_equal ["Actions allows dorny/paths-filter, which no workflow uses"], RepoAudit.actions_problems(*good, [])
  end

  def test_security_features
    repository = { "visibility" => "public", "security_and_analysis" => {
      "secret_scanning" => { "status" => "enabled" }, "secret_scanning_push_protection" => { "status" => "enabled" },
    } }
    assert_empty RepoAudit.security_problems(repository, { "enabled" => true }, true)
    assert_equal 5, RepoAudit.security_problems({ "visibility" => "private" }, { "enabled" => false }, false).size
  end

  def test_only_the_owner_can_push
    people = [{ "login" => "acarr", "permissions" => { "admin" => true, "push" => true } },
              { "login" => "reader", "permissions" => { "pull" => true, "push" => false } }]
    assert_empty RepoAudit.collaborator_problems(people)
    assert_equal ["helper can push to the repo"],
                 RepoAudit.collaborator_problems(people + [{ "login" => "helper", "permissions" => { "push" => true } }])
  end
end
