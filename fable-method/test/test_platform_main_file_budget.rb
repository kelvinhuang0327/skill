# frozen_string_literal: true

require 'minitest/autorun'

class PlatformMainFileBudgetTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  PLATFORMS = %w[claude codex gemini antigravity].freeze
  ROUTE = '沒有 Packet 的一般需求，照 v2 段落做完，不讀 references。'

  def test_each_platform_main_skill_fits_the_load_budget_and_has_the_router
    PLATFORMS.each do |platform|
      path = File.join(ROOT, "fable-method/platforms/#{platform}/fable-method/SKILL.md")
      contents = File.binread(path)

      assert_operator contents.bytesize, :<=, 12_288, "#{platform} main file is #{contents.bytesize} bytes"
      assert_includes contents.force_encoding(Encoding::UTF_8), ROUTE, "#{platform} is missing the Packet-flow router"
    end
  end
end
