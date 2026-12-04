#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "open3"

module RepoAudit
  ROOT = File.expand_path("..", __dir__)
  DEFAULT_REPOSITORY = "acarr/anelli"
  OWNER = "acarr"
  ADMIN_ROLE = 5
  REQUIRED_CHECKS = ["Lint", "Build + unit tests", "Changelog required"].freeze
  MAIN_RULES = %w[pull_request required_status_checks non_fast_forward deletion required_linear_history].freeze
  TAG_RULES = %w[creation update deletion].freeze
  GITHUB_OWNED = %w[actions github].freeze

  USAGE = <<~TEXT
    Usage: ruby scripts/repo-audit.rb [owner/repo]   (make repo-audit)
           ruby scripts/repo-audit.rb --help (or -h)

    Reads GitHub's live settings for the repo (default #{DEFAULT_REPOSITORY}) with `gh api` and fails if
    any protection is missing. Run it after setting the repo up, and any time later.

    It checks:
      - main's ruleset: PRs only, the required checks (#{REQUIRED_CHECKS.join(', ')}), no force push,
        no deletion, linear history; only the admin role may bypass it.
      - the v* tag ruleset: only the admin role may create, move or delete a release tag.
      - the release environment: #{OWNER} must approve, and it deploys only from v* tags.
      - no Actions secrets at repo level (signing secrets belong in the release environment).
      - Actions: selected actions only, SHA pinning required, no actions beyond what the workflows use,
        a read-only default token that can't approve PRs, approval for every outside contributor's run.
      - security: secret scanning and push protection, private vulnerability reporting, Dependabot alerts.
      - nobody but #{OWNER} can push.

    Needs `gh` signed in as the repo's admin (gh auth login).
  TEXT

  module_function

  def includes?(ruleset, *refs)
    (ruleset.dig("conditions", "ref_name", "include") || []).intersect?(refs)
  end

  def active(rulesets, target)
    rulesets.select { |ruleset| ruleset["target"] == target && ruleset["enforcement"] == "active" }
  end

  def rule_types(ruleset) = (ruleset["rules"] || []).map { |rule| rule["type"] }

  def bypass_problems(ruleset, name)
    others = (ruleset["bypass_actors"] || []).reject do |actor|
      actor["actor_type"] == "RepositoryRole" && actor["actor_id"] == ADMIN_ROLE
    end
    others.map { |actor| "#{name}: #{actor['actor_type']} #{actor['actor_id']} can bypass it (only the admin role may)" }
  end

  def main_ruleset_problems(rulesets)
    main = active(rulesets, "branch").find { |ruleset| includes?(ruleset, "~DEFAULT_BRANCH", "refs/heads/main") }
    return ["no active ruleset protects main"] unless main

    found = (MAIN_RULES - rule_types(main)).map { |type| "main's ruleset lacks the #{type} rule" }
    checks = main["rules"].find { |rule| rule["type"] == "required_status_checks" }
    contexts = (checks&.dig("parameters", "required_status_checks") || []).map { |check| check["context"] }
    missing = REQUIRED_CHECKS - contexts
    found << "main's ruleset does not require #{missing.join(', ')}" if missing.any?
    found + bypass_problems(main, "main's ruleset")
  end

  def tag_ruleset_problems(rulesets)
    tags = active(rulesets, "tag").find { |ruleset| includes?(ruleset, "refs/tags/v*") }
    return ["no active ruleset protects v* tags"] unless tags

    (TAG_RULES - rule_types(tags)).map { |type| "the v* tag ruleset lacks the #{type} rule" } +
      bypass_problems(tags, "the v* tag ruleset")
  end

  def environment_problems(environment, branch_policies)
    return ["there is no release environment"] unless environment

    found = []
    reviewers = (environment["protection_rules"] || [])
                .select { |rule| rule["type"] == "required_reviewers" }
                .flat_map { |rule| rule["reviewers"] || [] }
                .map { |reviewer| reviewer.dig("reviewer", "login") }
    found << "the release environment does not need #{OWNER}'s approval" unless reviewers.include?(OWNER)
    unless environment.dig("deployment_branch_policy", "custom_branch_policies")
      found << "the release environment can deploy from any branch (it must be v* tags only)"
    end
    policies = (branch_policies || []).map { |policy| [policy["type"], policy["name"]] }
    found << "the release environment deploys from #{policies.inspect}, not only tag v*" unless policies == [%w[tag v*]]
    found
  end

  def secret_problems(secrets)
    names = (secrets || []).map { |secret| secret["name"] }
    names.empty? ? [] : ["repo-level Actions secrets #{names.join(', ')}: move them to the release environment"]
  end

  def third_party_actions(workflow_texts)
    workflow_texts.flat_map { |text| text.scan(%r{uses:\s*([\w.-]+/[\w.-]+)(?:/[^@\s]*)?@}).flatten }
                  .reject { |action| GITHUB_OWNED.include?(action.split("/").first) }
                  .uniq.sort
  end

  def actions_problems(permissions, selected, workflow, fork_approval, used_actions)
    found = []
    found << "Actions may run any action (allow selected actions only)" unless permissions["allowed_actions"] == "selected"
    found << "Actions does not require actions pinned to a full commit SHA" unless permissions["sha_pinning_required"]
    if permissions["allowed_actions"] == "selected"
      found << "Actions allows every verified creator's actions" if selected["verified_allowed"]
      allowed = (selected["patterns_allowed"] || []).map { |pattern| pattern.split("@").first }
      extra = allowed - used_actions
      missing = used_actions - allowed
      found << "Actions allows #{extra.join(', ')}, which no workflow uses" if extra.any?
      found << "Actions does not allow #{missing.join(', ')}, which the workflows use" if missing.any?
    end
    found << "the default GITHUB_TOKEN can write (make it read-only)" unless workflow["default_workflow_permissions"] == "read"
    found << "Actions can approve pull requests" if workflow["can_approve_pull_request_reviews"]
    unless fork_approval["approval_policy"] == "all_external_contributors"
      found << "outside contributors' workflow runs don't all need approval"
    end
    found
  end

  def security_problems(repository, private_reporting, dependabot_alerts)
    found = []
    found << "the repo is not public" unless repository["visibility"] == "public"
    analysis = repository["security_and_analysis"] || {}
    found << "secret scanning is off" unless analysis.dig("secret_scanning", "status") == "enabled"
    found << "secret scanning push protection is off" unless analysis.dig("secret_scanning_push_protection", "status") == "enabled"
    found << "private vulnerability reporting is off" unless private_reporting["enabled"]
    found << "Dependabot alerts are off" unless dependabot_alerts
    found
  end

  def collaborator_problems(collaborators)
    (collaborators || []).reject { |person| person["login"] == OWNER }
                         .select { |person| person.fetch("permissions", {}).values_at("push", "maintain", "admin").any? }
                         .map { |person| "#{person['login']} can push to the repo" }
  end

  class Failure < StandardError; end

  class GitHub
    def initialize(repository)
      @repository = repository
    end

    def get(path, allow_missing: false)
      output, error, status = Open3.capture3("gh", "api", "-H", "X-GitHub-Api-Version: 2022-11-28", "repos/#{@repository}#{path}")
      return nil if allow_missing && error.include?("HTTP 404")
      raise Failure, "gh api repos/#{@repository}#{path} failed: #{error.strip}" unless status.success?

      output.strip.empty? ? {} : JSON.parse(output)
    end

    def exists?(path)
      _, error, status = Open3.capture3("gh", "api", "-H", "X-GitHub-Api-Version: 2022-11-28", "repos/#{@repository}#{path}")
      return true if status.success?
      return false if error.include?("HTTP 404")

      raise Failure, "gh api repos/#{@repository}#{path} failed: #{error.strip}"
    end
  end

  def audit(repository)
    github = GitHub.new(repository)
    repo = github.get("")
    rulesets = (github.get("/rulesets?includes_parents=false") || []).map { |summary| github.get("/rulesets/#{summary['id']}") }
    environment = github.get("/environments/release", allow_missing: true)
    policies = environment && github.get("/environments/release/deployment-branch-policies")["branch_policies"]
    workflows = Dir.glob(File.join(ROOT, ".github", "workflows", "*.yml")).map { |path| File.read(path) }
    permissions = github.get("/actions/permissions")
    selected = permissions["allowed_actions"] == "selected" ? github.get("/actions/permissions/selected-actions") : {}
    {
      "main" => main_ruleset_problems(rulesets),
      "v* tags" => tag_ruleset_problems(rulesets),
      "release environment" => environment_problems(environment, policies),
      "secrets" => secret_problems(github.get("/actions/secrets")["secrets"]),
      "Actions" => actions_problems(permissions, selected, github.get("/actions/permissions/workflow"),
                                    github.get("/actions/permissions/fork-pr-contributor-approval"),
                                    third_party_actions(workflows)),
      "security" => security_problems(repo, github.get("/private-vulnerability-reporting"),
                                      github.exists?("/vulnerability-alerts")),
      "people" => collaborator_problems(github.get("/collaborators?affiliation=all")),
    }
  end

  def report(results)
    results.each do |area, problems|
      if problems.empty?
        puts "✓ #{area}"
      else
        problems.each { |problem| puts "✗ #{area}: #{problem}" }
      end
    end
    results.values.all?(&:empty?)
  end

  def main(arguments)
    case arguments
    in ["--help"] | ["-h"] then puts USAGE
    in [] | [String] if arguments.none? { |argument| argument.start_with?("-") }
      repository = arguments.first || DEFAULT_REPOSITORY
      exit(report(audit(repository)) ? 0 : 1)
    else
      warn USAGE
      exit 2
    end
  rescue Failure => error
    warn "✗ #{error.message}"
    exit 1
  end
end

RepoAudit.main(ARGV) if $PROGRAM_NAME == __FILE__
