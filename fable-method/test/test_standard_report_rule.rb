# frozen_string_literal: true

require 'minitest/autorun'

class StandardReportRuleTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  FILES = %w[claude codex gemini antigravity].map { |name| "platforms/#{name}/fable-method/SKILL.md" } + ['shared/SKILL.md']
  # The receiving desk accepts exactly one fenced block made only of these lines.
  FIELDS = %w[task_id REPO ATTEMPT REVISION SCOPE SOURCE_PROVIDER OBSERVED_AT STATE SUMMARY BLOCKER NEXT_STEP
              EVIDENCE NOT_RUN VERIFICATION].freeze

  def rule(file)
    contents = File.read(File.join(ROOT, 'fable-method', file), encoding: 'UTF-8')
    contents[/^- \*\*標準回報.*?(?=^- \*\*禁止跨任務切換)/m] || flunk("#{file} is missing the standard report rule")
  end

  def test_every_main_file_shows_one_block_the_desk_can_read
    FILES.each do |file|
      blocks = rule(file).scan(/^```text\n(.*?)^```$/m).flatten
      assert_equal 1, blocks.length, file
      assert_equal FIELDS, blocks.first.lines.map { |line| line[/\A(\w+): \S/, 1] }, file
      assert_includes blocks.first, 'date -u +%Y-%m-%dT%H:%M:%SZ', file
    end
  end

  def test_projects_with_their_own_start_tool_do_not_report_twice
    FILES.each do |file|
      assert_match(/`AGENTS\.md` 沒有指定防重或啟動工具時/, rule(file), file)
      assert_match(/`DUPLICATE_RUN` 和 `WRONG_CONVERSATION` 不附/, rule(file), file)
    end
  end
end
