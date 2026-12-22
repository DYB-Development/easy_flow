require "test_helper"

class DevelopExpertReadingVisitsTest < ActiveSupport::TestCase
  test "the develop expert describes the four visit reads, each with an example" do
    expert = File.read(File.expand_path("../the_local/agents/easy_flow-develop.md", __dir__))
    code_blocks = expert.scan(/```ruby\n(.*?)```/m).flatten
    prose = expert.gsub(/```ruby\n.*?```/m, "")

    [ "run.value_at(", "run.latest_visit(", "run.last_visit", "run.visit_keys" ].each do |call|
      assert code_blocks.any? { |code| code.include?(call) }, "expected a Ruby example calling #{call}"
      assert_includes prose, "`#{call}", "expected the prose to describe #{call}"
    end
  end
end
