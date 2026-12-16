# frozen_string_literal: true

require 'minitest/autorun'

class WrongConversationRuleTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  PLATFORMS = %w[claude codex gemini antigravity].freeze

  def test_every_platform_main_file_has_the_wrong_conversation_status
    PLATFORMS.each do |platform|
      path = File.join(ROOT, "fable-method/platforms/#{platform}/fable-method/SKILL.md")
      contents = File.binread(path)

      assert_includes contents, 'WRONG_CONVERSATION', "#{platform} is missing the task-switch guard"
    end
  end
end
