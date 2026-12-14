# frozen_string_literal: true

module PacketFlowBundle
  def self.read(root, main_skill_relative_path)
    main_path = File.join(root, main_skill_relative_path)
    packet_flow_relative_path = main_skill_relative_path.sub(
      /SKILL\.md\z/, 'references/packet-flow.md'
    )
    [File.read(main_path), File.read(File.join(root, packet_flow_relative_path))].join("\n")
  end
end
