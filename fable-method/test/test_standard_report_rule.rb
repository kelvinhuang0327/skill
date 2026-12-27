# frozen_string_literal: true

require 'minitest/autorun'

class StandardReportRuleTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  FILES = %w[claude codex gemini antigravity].map { |name| "platforms/#{name}/fable-method/SKILL.md" } + ['shared/SKILL.md']
  # The receiving desk accepts exactly one fenced block made only of these lines.
  FIELDS = %w[task_id REPO ATTEMPT REVISION SCOPE SOURCE_PROVIDER OBSERVED_AT STATE SUMMARY BLOCKER NEXT_STEP
              EVIDENCE NOT_RUN VERIFICATION].freeze
  EXAMPLE_LINES = [
    'task_id: <任務代號，不含空格>',
    'REPO: <repo 名稱，不含 owner>',
    'ATTEMPT: <第幾次嘗試；只有重做同一代號才加 1>',
    'REVISION: <任務 worktree 的 git rev-parse HEAD，40 字元>',
    'SCOPE: <一句話範圍>',
    'SOURCE_PROVIDER: <claude、codex 或 gemini>',
    'OBSERVED_AT: <執行 date -u +%Y-%m-%dT%H:%M:%SZ 的結果>',
    'STATE: <REPORTED 或 BLOCKED>',
    'SUMMARY: <一句話結果>',
    'BLOCKER: <BLOCKED 才寫原因，否則 null>',
    'NEXT_STEP: <BLOCKED 才寫下一步，否則 null>',
    'EVIDENCE: none',
    'NOT_RUN: <沒做的檢查，沒有就寫 none>',
    'VERIFICATION: null'
  ].freeze

  def rule(file)
    contents = File.read(File.join(ROOT, 'fable-method', file), encoding: 'UTF-8')
    contents[/^- \*\*標準回報.*?(?=^- \*\*禁止跨任務切換)/m] || flunk("#{file} is missing the standard report rule")
  end

  def test_every_main_file_shows_one_block_the_desk_can_read
    shared_block = nil
    FILES.each do |file|
      blocks = rule(file).scan(/^```text\n(.*?)^```$/m).flatten
      assert_equal 1, blocks.length, file
      lines = blocks.first.lines.map(&:chomp)
      assert_equal FIELDS, lines.map { |line| line[/\A(\w+): \S/, 1] }, file
      assert_equal EXAMPLE_LINES, lines, file
      assert_equal shared_block || blocks.first, blocks.first, "#{file} does not match the shared report block"
      shared_block ||= blocks.first
    end
  end

  def test_repo_selection_uses_the_repo_whose_agents_rule_applies
    FILES.each do |file|
      report_rule = rule(file)
      assert_includes report_rule, '任務實際修改 repo 的 `AGENTS.md` 沒有指定防重或啟動工具時', file
      assert_includes report_rule, '此判斷只看任務實際修改 repo 的 `AGENTS.md`，與對話開啟資料夾無關', file
      assert_includes report_rule, '多 repo 任務以主要交付 repo 判斷並填入 `REPO`', file
    end
  end

  def test_report_exemptions_are_closed
    FILES.each do |file|
      report_rule = rule(file)
      assert_includes report_rule, '純問答、純唯讀、`DUPLICATE_RUN` 和 `WRONG_CONVERSATION` 不附。', file
      assert_equal 1, report_rule.scan('不附').length, file
    end
  end
end
