# frozen_string_literal: true

require 'minitest/autorun'
require_relative 'support/packet_flow_bundle'

class ResourceGatesPausedRuleTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  BASES = ['fable-method/shared', *%w[claude codex gemini antigravity].map { |platform| "fable-method/platforms/#{platform}/fable-method" }].freeze
  RULE = <<~TEXT.chomp
    The machine-wide heavy-compute lease is paused. The launcher does not take the heavy slot or check other tasks'
    heavy processes unless `FABLE_HEAVY_SCIENTIFIC_LEASE=on` is set in its environment. Do not wait for another
    task's computation before starting your own; check only that no process writes to your own task's surfaces.
  TEXT

  def test_paused_lease_rule_occurs_once_in_shared_and_all_four_platforms
    BASES.each do |base|
      text = PacketFlowBundle.read(ROOT, File.join(base, 'SKILL.md')).gsub(/\s+/, ' ')
      assert_equal 1, text.scan(Regexp.new(Regexp.escape(RULE.gsub(/\s+/, ' ')))).length, base
    end
  end

  def test_resource_guidance_never_demands_a_budget_authorization
    BASES.each do |base|
      text = File.read(File.join(ROOT, base, 'references/operational-gates.md'))
      refute_includes text, 'RESOURCE_BUDGET_INCREASE_REQUIRED', base
      section = text.split("## Shared workstation resource budget\n", 2).last.split("\n## ", 2).first.gsub(/\s+/, ' ')
      assert_includes section, 'default to 2 CPU-heavy workers', base
      assert_includes section, 'Use the worker count specified by the Packet', base
      assert_includes section, "Never stop, wait, or request authorization because of the worker count, machine load, or another task's computation.", base
      assert_includes section, 'Record the actual worker count in the task receipt.', base
      refute_includes section, 'FORBIDDEN', base
      checkpoint = File.read(File.join(ROOT, base, 'references/task-checkpoint.md'))
      assert_includes checkpoint, '`FABLE_HEAVY_SCIENTIFIC_LEASE=on`', base
    end
  end

  def test_codex_artifact_budget_guidance_applies_only_to_legacy_packets
    shared = File.read(File.join(ROOT, 'fable-method/shared/SKILL.md'))
    v2_section = shared.split("## Hard boundaries\n", 2).first
    assert_includes v2_section, 'Artifact budgets and worktree lifecycle'
    assert_includes v2_section, '只適用於含 `TASK_ID:` 的舊式 Packet，v2 跳過這段'

    adapter = File.read(File.join(ROOT, 'fable-method/shared/platforms/codex/adapter.md'))
    assert_includes adapter, 'references/codex-packet-runtime.md'
    codex_runtime = File.read(File.join(ROOT, 'fable-method/shared/platforms/codex/references/codex-packet-runtime.md'))
    assert_includes codex_runtime, 'This section applies only to legacy Task Packets that include a `TASK_ID:` line. In v2 mode, skip this section.'
    assert_includes codex_runtime, 'low space never blocks the command.'

    generated = File.read(File.join(ROOT, 'fable-method/platforms/codex/fable-method/SKILL.md'))
    assert_includes generated, 'references/codex-packet-runtime.md'
    refute_includes generated, 'This section applies only to legacy Task Packets'
    generated_reference = File.read(File.join(ROOT, 'fable-method/platforms/codex/fable-method/references/codex-packet-runtime.md'))
    assert_includes generated_reference, 'This section applies only to legacy Task Packets'
    assert_includes generated_reference, 'Codex Runtime Materialization'
  end
end
