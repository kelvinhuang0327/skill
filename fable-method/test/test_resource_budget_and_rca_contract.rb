# frozen_string_literal: true

require 'minitest/autorun'
require_relative 'support/contract_fixtures'
require_relative 'support/packet_flow_bundle'

class ResourceBudgetAndRcaContractTest < Minitest::Test
  include ContractFixtures
  SHARED_ROOT = File.expand_path('../shared', __dir__)
  SKILL = PacketFlowBundle.read(File.expand_path('../..', __dir__), 'fable-method/shared/SKILL.md')
  OPERATIONAL_GATES = File.read(File.join(SHARED_ROOT, 'references', 'operational-gates.md'))
  FLOWCHARTS = File.read(File.join(SHARED_ROOT, 'references', 'flowcharts.md'))
  FAILURE_MODES = File.read(File.join(SHARED_ROOT, 'references', 'failure-modes.md'))
  RCA_CONTRACT = [SKILL, FLOWCHARTS, FAILURE_MODES].join("\n")
  JUDGE_HANDOFF = File.read(File.join(SHARED_ROOT, 'references', 'judge-handoff.md'))
  TASK_CHECKPOINT = File.read(File.join(SHARED_ROOT, 'references', 'task-checkpoint.md'))
  # Recovery of a prior long-running execution is an explicit trigger now; its
  # prose moved from SKILL.md into this task-checkpoint section unchanged.
  RECOVERY = TASK_CHECKPOINT[/^## Long-running execution recovery\n.*?(?=^## )/m]
  JUDGE_TRIGGER_CONTRACT = {
    'SKILL.md' => SKILL,
    'references/judge-handoff.md' => JUDGE_HANDOFF,
    'references/flowcharts.md' => FLOWCHARTS,
    'references/failure-modes.md' => FAILURE_MODES
  }.freeze

  NUMBER_WORD = '(?:one|two|three|four|five|six|seven|eight|nine|ten|\\d+)'

  # An ordinal-position Judge trigger escalates by attempt number ("a second
  # retry ... is a trigger") instead of by the material unknown category.
  # Sentences are gated on Judge/escalation vocabulary, then split on clause
  # boundaries so a compound "X is not a trigger; Y is" cannot hide an
  # affirmative ordinal clause behind the negation in its first half.
  ORDINAL_ATTEMPT = /
    (?:second|third|fourth|fifth|sixth|nth|\d+(?:st|nd|rd|th))\s+
    (?:(?:consecutive|failed|unattributed|blind|repeated)\s+)*
    (?:retry|retries|attempt|attempts|failure|failures)
    |
    (?:retry|attempt|failure)\s+(?:number|count)
  /xi
  JUDGE_ESCALATION = /\b(?:judge|escalat\w*|trigger\w*)\b/i
  TRIGGER_NEGATION = /\b(?:not|no|never|neither|nor|without|merely)\b/i

  def assert_nonblocking_resource_guidance
    assert_guarded_contract(OPERATIONAL_GATES, [
      'Resource guidance is non-blocking.',
      'When the Packet does not specify a worker count, default to 2 CPU-heavy workers.',
      'Use the worker count specified by the Packet when it provides one.',
      'Record the actual worker count in the task receipt.'
    ], weakenings: {
      'Resource guidance is non-blocking.' => 'Resource guidance is blocking.',
      'default to 2 CPU-heavy workers.' => 'default to 8 CPU-heavy workers.'
    })
  end

  def test_cpu_heavy_default_is_two
    gates = linked_reference(SKILL, 'operational-gates.md')
    assert_equal OPERATIONAL_GATES, gates
    assert_nonblocking_resource_guidance
  end

  def test_no_authorization_gate_or_hard_worker_maximum_remains
    assert_nonblocking_resource_guidance
    refute_includes OPERATIONAL_GATES, 'CPU_BOUND_MAX_WORKERS_WITHOUT_OWNER_AUTHORIZATION:'
    refute_includes OPERATIONAL_GATES, '10-worker request is rejected without that authorization'
  end

  def test_worker_count_does_not_create_an_authorization_gate
    assert_match(/Never stop, wait, or request authorization because\s+of the worker count, machine load, or another task's computation\./,
                 OPERATIONAL_GATES)
  end

  def test_packet_worker_count_is_used_when_present
    assert_match(/Use the worker count specified by the\s+Packet when it provides one\./,
                 OPERATIONAL_GATES)
  end

  def test_resource_guidance_does_not_add_worker_selection_prohibitions
    assert_nonblocking_resource_guidance
    refute_includes OPERATIONAL_GATES, 'AUTO_CPU_SCALING:'
    refute_includes OPERATIONAL_GATES, 'ALL_CORE_EXECUTION:'
  end

  def test_ordinary_low_cpu_command_is_not_artificially_blocked
    assert_includes OPERATIONAL_GATES, 'Resource guidance is non-blocking.'
    assert_match(/Never stop, wait, or request authorization because\s+of the worker count, machine load, or another task's computation\./,
                 OPERATIONAL_GATES)
  end

  def test_hidden_thread_oversubscription_guidance_exists
    assert_match(/hidden\s+BLAS\/OpenMP thread oversubscription/, OPERATIONAL_GATES)
    assert_match(/technically applicable and without changing results/, OPERATIONAL_GATES)
    %w[OMP_NUM_THREADS MKL_NUM_THREADS OPENBLAS_NUM_THREADS NUMEXPR_NUM_THREADS].each do |variable|
      assert_includes OPERATIONAL_GATES, "#{variable}=1"
    end
  end

  def test_fourth_evidence_progressing_rca_step_is_permitted
    failures = linked_reference(SKILL, 'failure-modes.md')
    assert_guarded_contract(failures, [
      'Evidence-progressing RCA has no arbitrary numeric ceiling, but stop when scope, safety, authority, capability, proportionality, or discriminating evidence is exhausted.',
      'Each continuation must test a falsifiable hypothesis and materially reduce uncertainty.'
    ], weakenings: {'no arbitrary numeric ceiling' => 'a maximum of three attempts'})
    refute_match(/(?:fourth|later|\d+(?:st|nd|rd|th)) (?:attempt|step).*forbidden/i, RCA_CONTRACT)
  end

  def test_identical_blind_retry_is_not_evidence_progress
    assert_guarded_contract(linked_reference(SKILL, 'failure-modes.md'), [
      'Identical blind retries and speculative patches are not evidence progress.',
      'Each continuation must test a falsifiable hypothesis and materially reduce uncertainty.',
      'When a correction is applied, rerun the real check and retain its actual output.'
    ], weakenings: {'are not evidence progress.' => 'are evidence progress.'})
  end

  def test_no_fixed_numeric_retry_terminal_rule_remains
    refute_match(/evidence-backed attempts\s*<\s*\d+/i, RCA_CONTRACT)
    refute_match(/BLOCKED_AFTER_[A-Z0-9]+_EVIDENCE_BACKED_ATTEMPTS/, RCA_CONTRACT)
    refute_match(/#{NUMBER_WORD}-attempt bound/i, RCA_CONTRACT)
    refute_match(/after (?:exactly )?#{NUMBER_WORD} evidence-backed (?:failed )?(?:attempts|failures),? stop/i, RCA_CONTRACT)
    assert_guarded_contract(SKILL, [
      'stop when scope, safety, authority, capability, proportionality, or discriminating evidence is exhausted.'
    ], weakenings: {'discriminating evidence is exhausted.' => 'attempt number reaches three.'})
    failures = linked_reference(SKILL, 'failure-modes.md')
    assert_guarded_contract(failures, [
      'External credentials, permissions, missing runtimes, and unresolved authority remain blockers.',
      'A stop token is final for the current task authority: no mutation, equivalent command substitution, metadata workaround, upstream rewrite, or retry under a different action class until a new authoritative Owner instruction or valid Continuation Delta.'
    ])
  end

  def ordinal_judge_trigger_clauses(text)
    text.gsub(/\s+/, ' ').split(/(?<=\.)\s+/).flat_map do |sentence|
      next [] unless sentence.match?(JUDGE_ESCALATION)

      sentence.split(/;\s*/).select do |clause|
        clause.match?(ORDINAL_ATTEMPT) && !clause.match?(TRIGGER_NEGATION)
      end
    end
  end

  def test_ordinal_trigger_detector_flags_known_reintroductions
    [
      'A single acceptance failure is not a trigger; a second retry whose cause is still unattributed is.',
      'A single acceptance failure is not a trigger; a third failed attempt escalates to the Judge.',
      'The 2nd retry automatically triggers the Judge.',
      'Escalate to the Judge once the retry count reaches two.'
    ].each do |reintroduction|
      refute_empty ordinal_judge_trigger_clauses(reintroduction),
                   "detector missed an ordinal Judge trigger: #{reintroduction}"
    end
  end

  def test_ordinal_trigger_detector_permits_non_ordinal_semantics
    [
      'A single acceptance failure is not a trigger at any attempt number; material unknown still applies.',
      'A trigger never arises from ordinal position, including a second retry.',
      'Evidence-progressing RCA has no arbitrary numeric ceiling, so a fourth or later evidence-progressing step is permitted.'
    ].each do |permitted|
      assert_empty ordinal_judge_trigger_clauses(permitted),
                   "detector false-positived on permitted semantics: #{permitted}"
    end
  end

  def test_no_ordinal_position_judge_trigger_in_shared_contract
    JUDGE_TRIGGER_CONTRACT.each do |name, text|
      assert_empty ordinal_judge_trigger_clauses(text),
                   "#{name} escalates to the Judge by attempt number"
    end
  end

  def test_retired_ordinal_trigger_clause_is_absent_everywhere
    JUDGE_TRIGGER_CONTRACT.each do |name, text|
      refute_match(/a second retry whose cause is still unattributed/i, text,
                   "#{name} still carries the retired ordinal Judge trigger")
    end
  end

  # The category-based Judge trigger (including material unknown evidence) was
  # removed: a Judge now runs only on an explicit Packet or Owner request.
  def test_judge_trigger_is_an_explicit_request_not_a_category
    assert_guarded_contract(SKILL, [
      'A mandatory Judge trigger is an explicit request:',
      'Fable never creates a Judge from risk categories or file counts.',
      'A single acceptance failure is not a trigger by itself.'
    ], weakenings: {
      'never creates a Judge' => 'creates a Judge',
      'not a trigger by itself.' => 'always a trigger.'
    })
    ordinal_fixture = SKILL + ' A second failed attempt automatically triggers the Judge.'
    refute_empty ordinal_judge_trigger_clauses(ordinal_fixture)
    assert_empty ordinal_judge_trigger_clauses(SKILL)
  end

  def test_judge_handoff_defers_to_skill_for_the_trigger_definition
    assert_match(/The Judge trigger has one definition, in `SKILL\.md` "Route once"/, JUDGE_HANDOFF)
    assert_match(/Do not restate or widen that list\nhere\./, JUDGE_HANDOFF)
    refute_match(/acceptance failure/i, JUDGE_HANDOFF,
                 'judge-handoff.md restates Judge-trigger semantics instead of deferring to SKILL.md')
  end

  def compacted_skill
    refute_nil RECOVERY, 'task-checkpoint.md lost its long-running execution recovery section'
    assert_includes SKILL, 'references/task-checkpoint.md#long-running-execution-recovery'
    RECOVERY.gsub(/\s+/, ' ')
  end

  def recovery_clause(state)
    compacted_skill[/`#{Regexp.escape(state)}`:[^`]{0,160}/] || ''
  end

  def test_expensive_execution_recovery_classifies_exactly_four_states
    prose = compacted_skill
    %w[ACTIVE COMPLETE_VALID TERMINATED_INCOMPLETE UNRESOLVED].each do |state|
      assert_includes RECOVERY, "`#{state}`", "recovery section dropped recovery state #{state}"
    end
    assert_match(
      /classify the prior execution as exactly one of `ACTIVE`, `COMPLETE_VALID`, `TERMINATED_INCOMPLETE`, or `UNRESOLVED`/,
      prose
    )
    assert_match(
      /Session, quota, shell, or handoff loss does not prove execution failure/,
      prose
    )
    assert_match(
      /Resolve the exact scope-qualified process\/writer and canonical durable output/,
      prose
    )
    assert_match(/File existence alone is not `COMPLETE_VALID`/, prose)
  end

  def test_no_duplicate_launch_while_active_or_unresolved
    prose = compacted_skill
    assert_match(/`ACTIVE`: wait, observe, or attach; never launch a duplicate/, prose)
    assert_match(/`UNRESOLVED`: stop rather than risk concurrent or duplicate execution/, prose)
    refute_match(/rerun is permitted/, recovery_clause('ACTIVE'))
    refute_match(/rerun is permitted/, recovery_clause('UNRESOLVED'))
    refute_match(/launch a duplicate/, recovery_clause('ACTIVE').sub(/never launch a duplicate/, ''))
  end

  def test_complete_valid_reuses_output_and_does_not_rerun
    prose = compacted_skill
    assert_match(/`COMPLETE_VALID`: reuse the existing output; do not rerun/, prose)
    refute_match(/rerun is permitted/, recovery_clause('COMPLETE_VALID'))
  end

  def test_rerun_is_permitted_only_on_terminated_incomplete
    assert_match(/`TERMINATED_INCOMPLETE`: rerun is permitted/, compacted_skill)
    %w[ACTIVE COMPLETE_VALID UNRESOLVED].each do |state|
      refute_match(/rerun is permitted/, recovery_clause(state),
                   "#{state} must not authorize rerun")
    end
  end

  def test_determinism_reuses_same_result_without_upstream_recomputation
    prose = compacted_skill
    assert_match(
      /When acceptance concerns serialization or artifact byte determinism, reuse the same already-computed semantic result/,
      prose
    )
    assert_match(/independently serialize or reconstruct the serialized bytes, and compare them/, prose)
    assert_match(
      /Do not rerun an expensive upstream computation solely for byte-level determinism/,
      prose
    )
  end

  def test_independent_replay_is_required_only_when_packet_makes_replay_acceptance
    prose = compacted_skill
    assert_match(
      /Independent algorithm\/process replay is required only when the Packet explicitly makes replay part of acceptance/,
      prose
    )
    assert_match(
      /Do not weaken existing `NOT RUN`, retry-ledger, RCA, Judge, or evidence-honesty rules/,
      prose
    )
  end
end
